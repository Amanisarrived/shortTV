import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Sirf save karo — FCM khud background mein dikhata hai
  await NotificationService.instance.saveNotification(message);
}

class NotificationService {
  static NotificationService instance = NotificationService._();
  NotificationService._();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _permissionAskedKey = 'notification_permission_asked';
  static const String _notificationsKey = 'notifications_list';

  /// Notification tap ka data (movie_id, type...). HomeScreen isse sunta hai
  /// aur movie kholta hai. Home abhi bana na ho (splash) toh yahin rukta hai.
  final ValueNotifier<Map<String, String>?> pendingOpen = ValueNotifier(null);
  final Set<String> _handledTaps = {};

  /// Tap ka data — sirf tab jab isse kuch khul sakta hai
  static bool isOpenable(Map<String, dynamic>? data) =>
      data != null &&
      (data['type'] == 'new_movies' ||
          data['type'] == 'open_shorts' ||
          int.tryParse('${data['movie_id'] ?? ''}') != null);

  void _queueOpen(Map<String, dynamic>? data, {String? tapId}) {
    if (!isOpenable(data)) return;
    // Same tap do raaste se aa sakta hai (initial + opened) — ek hi baar
    if (tapId != null && !_handledTaps.add(tapId)) return;
    pendingOpen.value = data!.map((k, v) => MapEntry(k, '$v'));
  }

  /// In-app notification list se tap
  void openFromHistory(Map<String, dynamic> data) =>
      _queueOpen({...data, '_source': 'in_app_list'});

  Map<String, dynamic>? _decodePayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      return jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> init() async {
    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      // App khula tha, humne notification dikhaya, user ne tap kiya
      onDidReceiveNotificationResponse: (resp) =>
          _queueOpen(_decodePayload(resp.payload), tapId: 'local-${resp.id}'),
    );

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // App background mein tha — system notification tap
    FirebaseMessaging.onMessageOpenedApp.listen(
      (m) => _queueOpen(m.data, tapId: m.messageId),
    );

    // App band tha — notification tap se khula
    try {
      final initial = await _fcm.getInitialMessage();
      if (initial != null) {
        _queueOpen(initial.data, tapId: initial.messageId);
      }
      // App band tha, aur tap hamare (foreground wale) local notification pe
      final launch = await _localNotifications
          .getNotificationAppLaunchDetails();
      final resp = launch?.notificationResponse;
      if (launch?.didNotificationLaunchApp == true && resp != null) {
        _queueOpen(_decodePayload(resp.payload), tapId: 'local-${resp.id}');
      }
    } catch (e) {
      debugPrint('Notification launch check failed: $e');
    }

    // Foreground message — pehle lagao, taaki neeche kuch fail ho toh bhi chale
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      showLocalNotification(message);
      saveNotification(message);
    });

    try {
      await _fcm.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );
    } catch (e) {
      debugPrint('Foreground options failed: $e');
    }

    // Topic subscribe background mein — Play Services / network ki dikkat se
    // app start atakna nahi chahiye (pehle yahi app ko logo pe rok deta tha)
    _subscribeTopics();
  }

  Future<void> _subscribeTopics({bool isRetry = false}) async {
    final topics = [
      'all',
      'shorttv',
      // Sirf debug builds — Console/panel se test push, real users ko nahi
      if (kDebugMode) 'debug_devices',
    ];
    var failed = false;
    for (final t in topics) {
      try {
        await _fcm.subscribeToTopic(t).timeout(const Duration(seconds: 15));
      } catch (e) {
        failed = true;
        debugPrint('Topic "$t" subscribe failed: $e');
      }
    }
    // Ek baar dobara koshish; phir agle app open pe
    if (failed && !isRetry) {
      Future.delayed(
        const Duration(seconds: 30),
        () => _subscribeTopics(isRetry: true),
      );
    }
  }

  Future<bool> shouldShowPermissionScreen() async {
    final prefs = await SharedPreferences.getInstance();
    final askedCount = prefs.getInt(_permissionAskedKey) ?? 0;
    return askedCount < 2;
  }

  Future<bool> requestPermission() async {
    final prefs = await SharedPreferences.getInstance();
    final askedCount = prefs.getInt(_permissionAskedKey) ?? 0;
    await prefs.setInt(_permissionAskedKey, askedCount + 1);

    final settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    return settings.authorizationStatus == AuthorizationStatus.authorized;
  }

  Future<String?> getToken() async {
    return await _fcm.getToken();
  }

  Future<void> showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    await _localNotifications.show(
      id: notification.hashCode,
      title: notification.title,
      body: notification.body,
      // Tap pe movie kholne ke liye data saath bhejo
      payload: message.data.isEmpty ? null : jsonEncode(message.data),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'shorttv_channel',
          'ShortTV Notifications',
          channelDescription: 'ShortTV app notifications',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }

  Future<void> saveNotification(RemoteMessage message) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getStringList(_notificationsKey) ?? [];

    // Duplicate check — same title+body same time pe nahi aana chahiye
    final newTitle = message.notification?.title ?? '';
    final newBody = message.notification?.body ?? '';

    if (existing.isNotEmpty) {
      final last = jsonDecode(existing.first) as Map<String, dynamic>;
      final lastTime = last['time'] as int;
      final now = DateTime.now().millisecondsSinceEpoch;
      // 5 second ke andar same notification ignore karo
      if (last['title'] == newTitle &&
          last['body'] == newBody &&
          (now - lastTime) < 5000) {
        return;
      }
    }

    final notif = {
      'title': newTitle,
      'body': newBody,
      'time': DateTime.now().millisecondsSinceEpoch,
      'read': false,
      // List se tap karke movie kholne ke liye
      if (message.data.isNotEmpty) 'data': message.data,
    };

    existing.insert(0, jsonEncode(notif));
    if (existing.length > 50) existing.removeLast();
    await prefs.setStringList(_notificationsKey, existing);
  }

  Future<List<Map<String, dynamic>>> getNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_notificationsKey) ?? [];
    return list.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
  }

  Future<int> getUnreadCount() async {
    final notifications = await getNotifications();
    return notifications.where((n) => n['read'] == false).length;
  }

  Future<void> markAllRead() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_notificationsKey) ?? [];
    final updated = list.map((e) {
      final map = jsonDecode(e) as Map<String, dynamic>;
      map['read'] = true;
      return jsonEncode(map);
    }).toList();
    await prefs.setStringList(_notificationsKey, updated);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_notificationsKey);
  }
}
