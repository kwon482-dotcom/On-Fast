import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_settings.dart';
import '../services/database_service.dart';
import '../services/locale_service.dart';
import '../services/notification_service.dart';
import '../services/review_service.dart';
import '../services/sound_service.dart';
import '../services/update_service.dart';
import '../services/widget_service.dart';
import '../widgets/onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _appVersion = '1.0.0 (1)';
  late final TextEditingController _nicknameController;

  @override
  void initState() {
    super.initState();
    _nicknameController =
        TextEditingController(text: AppSettings.userNickname.value);
    _loadPackageInfo();
    _syncNotificationPermission();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = '${info.version} (${info.buildNumber})');
      }
    } catch (_) {}
  }

  Future<void> _syncNotificationPermission() async {
    if (AppSettings.dailyReminderEnabled.value) {
      final enabled = await NotificationService.areNotificationsEnabled();
      if (!enabled) {
        await AppSettings.setDailyReminderEnabled(false);
      }
    }
  }

  Future<void> _exportBackup() async {
    final box = context.findRenderObject() as RenderBox?;
    final shareOrigin = (box != null && box.hasSize)
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      final jsonStr = await DatabaseService.exportBackupJson();
      final dateStr = DateTime.now().toIso8601String().substring(0, 10);
      final fileName = 'on_fast_backup_$dateStr.json';

      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/$fileName');
      await tempFile.writeAsString(jsonStr, flush: true);

      if (!kIsWeb && Platform.isAndroid) {
        try {
          final dlDir = Directory('/storage/emulated/0/Download');
          if (await dlDir.exists()) {
            await File('${dlDir.path}/$fileName')
                .writeAsString(jsonStr, flush: true);
          }
        } catch (_) {}
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(tempFile.path, mimeType: 'application/json', name: fileName),
          ],
          subject: fileName,
          sharePositionOrigin: shareOrigin,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              LocaleService.tr('backup_export_fail', {'error': '$e'}),
            ),
          ),
        );
      }
    }
  }

  Future<void> _importBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(LocaleService.tr('backup_import')),
        content: Text(LocaleService.tr('backup_import_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(LocaleService.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(LocaleService.tr('btn_select_file')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked == null || picked.path == null) return;
      final jsonStr = await File(picked.path!).readAsString();
      final ok = await DatabaseService.importBackupJson(jsonStr);
      if (!mounted) return;

      if (ok) {
        AppSettings.notifyDataChanged();
        await WidgetService.updateWidget();
        await NotificationService.refreshAllNotifications();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(LocaleService.tr('restore_success'))),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(LocaleService.tr('backup_invalid_format'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              LocaleService.tr('backup_import_fail', {'error': '$e'}),
            ),
          ),
        );
      }
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openContactEmail() async {
    final subject =
        Uri.encodeComponent(LocaleService.tr('email_inquiry_subject'));
    final uri = Uri.parse('mailto:onfast@gyugyu.net?subject=$subject');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleService.currentLocale,
      builder: (context, locale, _) {
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 50,
            title: Text(LocaleService.tr('settings_title')),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
            children: [
              _buildNicknameCard(isDark),
              const SizedBox(height: 10),
              _buildAppearanceCard(isDark),
              const SizedBox(height: 10),
              _buildCurrencyCard(isDark),
              const SizedBox(height: 10),
              _buildSoundCard(isDark),
              const SizedBox(height: 10),
              _buildNotificationCard(isDark),
              const SizedBox(height: 10),
              _buildLanguageCard(locale, isDark),
              const SizedBox(height: 10),
              _buildDataCard(isDark),
              const SizedBox(height: 10),
              // iOS 심사 Guideline 2.3.10 대응: iOS에서는 교차 홍보 카드 비노출
              if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) ...[
                _buildEcosystemCard(isDark),
                const SizedBox(height: 10),
              ],
              _buildAppInfoCard(isDark),
            ],
          ),
        );
      },
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: child,
    );
  }

  Widget _buildNicknameCard(bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('nickname_title'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nicknameController,
                  decoration: InputDecoration(
                    hintText: LocaleService.tr('nickname_hint'),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () async {
                  await AppSettings.setUserNickname(
                    _nicknameController.text.trim(),
                  );
                  await NotificationService.refreshAllNotifications();
                  if (mounted) {
                    FocusScope.of(context).unfocus();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(LocaleService.tr('nickname_saved')),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  }
                },
                child: Text(LocaleService.tr('save')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceCard(bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('appearance_title'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: AppSettings.themeMode,
            builder: (context, mode, _) {
              return SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text(LocaleService.tr('theme_system')),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text(LocaleService.tr('theme_light')),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text(LocaleService.tr('theme_dark')),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) => AppSettings.setThemeMode(s.first),
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            LocaleService.tr('pastel_theme'),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<PastelTheme>(
            valueListenable: AppSettings.currentPastelTheme,
            builder: (context, current, _) {
              return Wrap(
                spacing: 8,
                children: PastelTheme.values.map((t) {
                  final selected = t == current;
                  return ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: t.primary, radius: 7),
                    label: Text(t.label, style: const TextStyle(fontSize: 11.5)),
                    selected: selected,
                    onSelected: (_) => AppSettings.setPastelTheme(t),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            LocaleService.tr('font_size'),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<AppFontSize>(
            valueListenable: AppSettings.appFontSize,
            builder: (context, current, _) {
              return SegmentedButton<AppFontSize>(
                segments: AppFontSize.values
                    .map(
                      (f) => ButtonSegment(value: f, label: Text(f.label)),
                    )
                    .toList(),
                selected: {current},
                onSelectionChanged: (s) => AppSettings.setFontSize(s.first),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCurrencyCard(bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('currency_title'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String>(
            valueListenable: AppSettings.currencyCode,
            builder: (context, code, _) {
              return SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'KRW', label: Text('₩ KRW')),
                  ButtonSegment(value: 'JPY', label: Text('¥ JPY')),
                  ButtonSegment(value: 'USD', label: Text('\$ USD')),
                ],
                selected: {code},
                onSelectionChanged: (s) async {
                  await AppSettings.setCurrencyCode(s.first);
                  await WidgetService.updateWidget();
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSoundCard(bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('sound_section'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: AppSettings.soundEnabled,
            builder: (context, enabled, _) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(LocaleService.tr('sound_toggle')),
                value: enabled,
                onChanged: (v) async {
                  await AppSettings.setSoundEnabled(v);
                  if (v) SoundService.playPreview();
                },
              );
            },
          ),
          ValueListenableBuilder<bool>(
            valueListenable: AppSettings.vibrationEnabled,
            builder: (context, enabled, _) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(LocaleService.tr('vibration_toggle')),
                value: enabled,
                onChanged: (v) async {
                  await AppSettings.setVibrationEnabled(v);
                  if (v) HapticFeedback.mediumImpact();
                },
              );
            },
          ),
          TextButton.icon(
            onPressed: SoundService.playPreview,
            icon: const Icon(Icons.volume_up_rounded, size: 18),
            label: Text(LocaleService.tr('sound_preview')),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('notif_section'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: AppSettings.dailyReminderEnabled,
            builder: (context, enabled, _) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(LocaleService.tr('notif_daily_toggle')),
                value: enabled,
                onChanged: (v) async {
                  if (v) {
                    final granted = await NotificationService.requestPermission();
                    if (!granted) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              LocaleService.tr('notif_permission_denied'),
                            ),
                            action: SnackBarAction(
                              label: LocaleService.tr(
                                'settings_notif_open_settings',
                              ),
                              onPressed:
                                  NotificationService.openNotificationSettings,
                            ),
                          ),
                        );
                      }
                      return;
                    }
                  }
                  await AppSettings.setDailyReminderEnabled(v);
                  await NotificationService.refreshAllNotifications();
                },
              );
            },
          ),
          ValueListenableBuilder<TimeOfDay>(
            valueListenable: AppSettings.dailyReminderTime,
            builder: (context, time, _) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(LocaleService.tr('notif_daily_time')),
                trailing: Text(
                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: time,
                  );
                  if (picked != null) {
                    await AppSettings.setDailyReminderTime(picked);
                    await NotificationService.refreshAllNotifications();
                  }
                },
              );
            },
          ),
          TextButton.icon(
            onPressed: () async {
              final ok = await NotificationService.showTestNotification();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    ok
                        ? LocaleService.tr('notif_test_sent')
                        : LocaleService.tr('notif_permission_denied'),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.notifications_active_outlined, size: 18),
            label: Text(LocaleService.tr('notif_test')),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageCard(Locale locale, bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('language_title'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ko', label: Text('한국어')),
              ButtonSegment(value: 'ja', label: Text('日本語')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {locale.languageCode},
            onSelectionChanged: (s) async {
              await LocaleService.changeLocale(s.first);
              await WidgetService.updateWidget();
              await NotificationService.refreshAllNotifications();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDataCard(bool isDark) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('data_section'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.upload_file_rounded, size: 20),
            title: Text(LocaleService.tr('backup_export')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: _exportBackup,
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.download_rounded, size: 20),
            title: Text(LocaleService.tr('backup_import')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: _importBackup,
          ),
        ],
      ),
    );
  }

  Widget _buildEcosystemCard(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color:
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.apps_rounded,
            color: Theme.of(context).colorScheme.primary,
            size: 18,
          ),
        ),
        title: Text(
          LocaleService.tr('ecosystem_title'),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        subtitle: Text(
          LocaleService.tr('ecosystem_subtitle'),
          style: TextStyle(
            fontSize: 10.5,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        trailing: const Icon(Icons.open_in_new_rounded, size: 16),
        onTap: () => _openUrl('https://kwon482-dotcom.github.io'),
      ),
    );
  }

  Widget _buildAppInfoCard(bool isDark) {
    final divider = Divider(
      height: 1,
      color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.help_outline_rounded, size: 18),
            title: Text(LocaleService.tr('onboarding_replay')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const OnboardingScreen(isReviewMode: true),
                ),
              );
            },
          ),
          divider,
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.star_rate_rounded,
                color: Color(0xFFF59E0B), size: 18),
            title: Text(LocaleService.tr('rate_app')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () {
              HapticFeedback.lightImpact();
              ReviewService.openStoreListing();
            },
          ),
          divider,
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.mail_outline_rounded, size: 18),
            title: Text(LocaleService.tr('contact_support')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: _openContactEmail,
          ),
          divider,
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined, size: 18),
            title: Text(LocaleService.tr('privacy_policy')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () => _openUrl(
              'https://kwon482-dotcom.github.io/privacy-onfast.html',
            ),
          ),
          divider,
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.policy_outlined, size: 18),
            title: Text(LocaleService.tr('oss_licenses')),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () => showLicensePage(
              context: context,
              applicationName: LocaleService.tr('app_name'),
              applicationVersion: _appVersion,
            ),
          ),
          divider,
          InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              UpdateService.checkForUpdate(context, isManualCheck: true);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    LocaleService.tr('version'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        _appVersion,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.refresh_rounded, size: 13),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
