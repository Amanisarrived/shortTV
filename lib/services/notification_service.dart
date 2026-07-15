import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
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

  Future<void> init() async {
    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _fcm.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: false,
      sound: false,
    );

    await _fcm.subscribeToTopic('all');
    await _fcm.subscribeToTopic('shorttv');

    // Foreground message
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      showLocalNotification(message);
      saveNotification(message);
    });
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
