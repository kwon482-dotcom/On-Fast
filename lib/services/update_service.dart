import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

import 'locale_service.dart';

class UpdateService {
  static bool _isChecking = false;

  static Future<void> checkForUpdate(
    BuildContext context, {
    bool isManualCheck = false,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      if (isManualCheck && context.mounted) {
        _showSnackBar(context, LocaleService.tr('update_latest_version'));
      }
      return;
    }

    if (_isChecking) return;
    _isChecking = true;

    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.installStatus == InstallStatus.downloaded) {
        if (context.mounted) _showRestartSnackBar(context);
        return;
      }

      if (info.updateAvailability == UpdateAvailability.updateAvailable) {
        if (info.flexibleUpdateAllowed) {
          final result = await InAppUpdate.startFlexibleUpdate();
          if (result == AppUpdateResult.success && context.mounted) {
            _showRestartSnackBar(context);
          }
        } else if (info.immediateUpdateAllowed) {
          await InAppUpdate.performImmediateUpdate();
        }
      } else if (isManualCheck && context.mounted) {
        _showSnackBar(context, LocaleService.tr('update_latest_version'));
      }
    } catch (e) {
      debugPrint('[UpdateService] checkForUpdate error: $e');
      if (isManualCheck && context.mounted) {
        _showSnackBar(context, LocaleService.tr('update_latest_version'));
      }
    } finally {
      _isChecking = false;
    }
  }

  static void _showRestartSnackBar(BuildContext context) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(LocaleService.tr('update_downloaded')),
        duration: const Duration(days: 1),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: LocaleService.tr('update_restart'),
          onPressed: () {
            InAppUpdate.completeFlexibleUpdate().catchError((_) {});
          },
        ),
      ),
    );
  }

  static void _showSnackBar(BuildContext context, String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
