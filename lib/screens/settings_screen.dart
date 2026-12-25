import '../services/reminder_service.dart';
import 'package:flutter/foundation.dart';
// ignore_for_file: unused_element_parameter

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/video_provider.dart';
import '../services/cache_service.dart';
import '../utils/app_theme.dart';
import '../utils/snackbar_utils.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bgColor,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppTheme.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Settings',
                      style: TextStyle(
                        color: context.textColor,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ShortTV card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.accent.withAlpha(30),
                            context.cardColor,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.accent.withAlpha(60),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppTheme.accent,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: AppTheme.accent.withAlpha(80),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Text(
                                'S',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RichText(
                                  text: const TextSpan(
                                    children: [
                                      TextSpan(
                                        text: 'Short',
                                        style: TextStyle(
                                          color: AppTheme.accent,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      TextSpan(
                                        text: 'TV',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Watch. Enjoy. Repeat.',
                                  style: TextStyle(
                                    color: context.subTextColor,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 28),

                    _SectionTitle(title: 'General'),
                    const SizedBox(height: 10),

                    _SettingsTile(
                      icon: Icons.refresh_rounded,
                      iconColor: Colors.blue,
                      title: 'Refresh Content',
                      subtitle: 'Fetch latest videos',
                      onTap: () async {
                        final provider = context.read<VideoProvider>();
                        await provider.forceRefresh();
                        if (!context.mounted) return;
                        SnackbarUtils.show(
                          context,
                          message: 'Content refreshed!',
                          isSuccess: true,
                        );
                      },
                    ),

                    const _ReminderToggle(),

                    // Sirf debug build: reminder 1 min mein — phone pe test
                    if (kDebugMode)
                      _SettingsTile(
                        icon: Icons.bug_report_rounded,
                        iconColor: Colors.orange,
                        title: 'Test reminder (debug)',
                        subtitle:
                            'Fires in 1 minute — lock the phone to see it',
                        onTap: () async {
                          await ReminderService.scheduleTestInOneMinute(
                            context.read<VideoProvider>(),
                          );
                          if (!context.mounted) return;
                          SnackbarUtils.show(
                            context,
                            message: 'Reminder in ~1 minute',
                            isSuccess: true,
                          );
                        },
                      ),

                    const SizedBox(height: 24),

                    _SectionTitle(title: 'About'),
                    const SizedBox(height: 10),

                    _SettingsTile(
                      icon: Icons.info_outline_rounded,
                      iconColor: Colors.purple,
                      title: 'App Version',
                      subtitle: 'v1.0.0',
                      onTap: () {},
                      showArrow: false,
                    ),

                    _SettingsTile(
                      icon: Icons.star_outline_rounded,
                      iconColor: Colors.amber,
                      title: 'Rate Us',
                      subtitle: 'Love ShortTV? Rate us!',
                      onTap: () async {
                        final uri = Uri.parse(
                          'https://play.google.com/store/apps/details?id=com.aman.shorttv',
                        );
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                    ),

                    _SettingsTile(
                      icon: Icons.share_rounded,
                      iconColor: Colors.teal,
                      title: 'Share App',
                      subtitle: 'Share with friends',
                      onTap: () {
                        SharePlus.instance.share(
                          ShareParams(
                            text:
                                'Check out ShortTV — Watch amazing short videos! 🎬\nhttps://play.google.com/store/apps/details?id=com.aman.shorttv',
                            subject: 'ShortTV App',
                          ),
                        );
                      },
                    ),

                    _SettingsTile(
                      icon: Icons.privacy_tip_outlined,
                      iconColor: Colors.indigo,
                      title: 'Privacy Policy',
                      subtitle: 'Read our privacy policy',
                      onTap: () async {
                        final uri = Uri.parse(
                          'https://sites.google.com/view/shorttv26/home',
                        );
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                    ),

                    const SizedBox(height: 24),

                    _SectionTitle(title: 'Storage'),
                    const SizedBox(height: 10),

                    _SettingsTile(
                      icon: Icons.delete_outline_rounded,
                      iconColor: Colors.red,
                      title: 'Clear Cache',
                      subtitle: 'Free up space',
                      onTap: () async {
                        final provider = context.read<VideoProvider>();
                        await CacheService.clearCache();
                        await provider.forceRefresh();
                        if (!context.mounted) return;
                        SnackbarUtils.show(
                          context,
                          message: 'Cache cleared!',
                          isSuccess: true,
                        );
                      },
                    ),

                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        color: context.subTextColor,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.5,
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool showArrow;

  const _SettingsTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: context.cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withAlpha(10), width: 0.8),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withAlpha(30),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: context.textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(color: context.subTextColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (showArrow)
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: context.subTextColor,
                size: 14,
              ),
          ],
        ),
      ),
    );
  }
}

/// "Daily reminder" on/off — user ki marzi (Android settings jaisa)
class _ReminderToggle extends StatefulWidget {
  const _ReminderToggle();

  @override
  State<_ReminderToggle> createState() => _ReminderToggleState();
}

class _ReminderToggleState extends State<_ReminderToggle> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    ReminderService.isUserEnabled().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  Future<void> _set(bool v) async {
    setState(() => _on = v);
    await ReminderService.setUserEnabled(v, context.read<VideoProvider>());
  }

  @override
  Widget build(BuildContext context) {
    final on = _on ?? true;
    return _SettingsTile(
      icon: Icons.alarm_rounded,
      iconColor: AppTheme.accent,
      title: 'Daily reminder',
      subtitle: 'A nudge at your usual movie time',
      showArrow: false,
      onTap: () => _set(!on),
      trailing: Switch(
        value: on,
        activeThumbColor: AppTheme.accent,
        onChanged: _on == null ? null : _set,
      ),
    );
  }
}
