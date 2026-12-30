import 'dart:io';

import 'package:flutter/services.dart';

/// Best-effort local OS notifications for due task reminders.
///
/// Android uses a small native channel in MainActivity; Linux uses
/// `notify-send`; other platforms fall back to the in-app SnackBar.
class TaskReminderNotifications {
  TaskReminderNotifications._();

  static const MethodChannel _channel = MethodChannel(
    'com.r0madeus.locus/notifications',
  );

  static Future<bool> show({
    required int id,
    required String title,
    required String body,
  }) async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('notify', {
          'id': id,
          'title': title,
          'body': body,
        });
        return ok == true;
      } catch (_) {
        return false;
      }
    }
    if (Platform.isLinux) {
      try {
        final result = await Process.run('notify-send', [title, body]);
        return result.exitCode == 0;
      } catch (_) {
        return false;
      }
    }
    return false;
  }
}
