import 'package:flutter/foundation.dart' show kIsWeb, debugPrint, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/note_model.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static void Function(int noteId)? _onNotificationTap;
  static int? _pendingNoteId;

  static int? consumePendingNoteId() {
    final id = _pendingNoteId;
    _pendingNoteId = null;
    return id;
  }

  static const String _channelId = 'easy_quill_reminders';
  static const String _channelName = 'Notiz-Erinnerungen';
  static const String _channelDescription =
      'Erinnerungen für deine Notizen in Easy Quill';

  static bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  static int notificationIdForNote(int noteId) => noteId & 0x7FFFFFFF;

  static Future<void> initialize({
    void Function(int noteId)? onNotificationTap,
  }) async {
    _onNotificationTap = onNotificationTap;
    if (_initialized || !_isSupportedPlatform) return;
    try {
      tz.initializeTimeZones();
      try {
        final tzInfo = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
      } catch (e) {
        debugPrint('NotificationService timezone fallback: $e');
      }

      const androidSettings =
          AndroidInitializationSettings('@mipmap/launcher_icon');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final id = int.tryParse(response.payload ?? '');
          if (id == null) return;
          if (_onNotificationTap != null) {
            _onNotificationTap!(id);
          } else {
            _pendingNoteId = id;
          }
        },
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        final launchId =
            int.tryParse(launchDetails?.notificationResponse?.payload ?? '');
        if (launchId != null) {
          _pendingNoteId = launchId;
        }
      }

      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      }

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService.initialize error: $e');
    }
  }

  static NotificationDetails _reminderNotificationDetails() {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/launcher_icon',
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    return const NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
    );
  }

  static Future<void> syncNoteReminder(NoteModel note) async {
    if (!_initialized || !_isSupportedPlatform) return;
    if (note.id == NoteModel.autoIncrementId || note.id <= 0) return;

    final reminderAt = note.reminderAt;
    if (reminderAt == null ||
        note.isDeleted ||
        note.isArchived ||
        !reminderAt.isAfter(DateTime.now())) {
      await cancelReminder(note.id);
      return;
    }

    final notifId = notificationIdForNote(note.id);
    final title = note.title.trim().isEmpty
        ? 'Erinnerung: Easy Quill'
        : note.title.trim();
    final previewText = _extractPreview(note);
    final body = previewText.isEmpty
        ? 'Du hast eine Erinnerung für diese Notiz gesetzt.'
        : previewText;
    final scheduledDate = tz.TZDateTime.from(reminderAt, tz.local);
    final details = _reminderNotificationDetails();

    try {
      await _plugin.zonedSchedule(
        id: notifId,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: note.id.toString(),
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: notifId,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: note.id.toString(),
        );
      } catch (e) {
        debugPrint('NotificationService.syncNoteReminder error: $e');
      }
    }
  }

  static Future<void> cancelReminder(int noteId) async {
    if (!_initialized || !_isSupportedPlatform) return;
    if (noteId <= 0) return;
    try {
      await _plugin.cancel(id: notificationIdForNote(noteId));
    } catch (e) {
      debugPrint('NotificationService.cancelReminder error: $e');
    }
  }

  static Future<void> rescheduleAllReminders(List<NoteModel> notes) async {
    if (!_initialized || !_isSupportedPlatform) return;
    try {
      await _plugin.cancelAll();
      for (final note in notes) {
        await syncNoteReminder(note);
      }
    } catch (e) {
      debugPrint('NotificationService.rescheduleAllReminders error: $e');
    }
  }

  static String _extractPreview(NoteModel note) {
    final raw = note.isMarkdown
        ? note.markdownText
        : note.toQuillDocument().toPlainText();
    final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length <= 120) return cleaned;
    return '${cleaned.substring(0, 117)}...';
  }
}
