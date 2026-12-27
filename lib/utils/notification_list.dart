import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:chores/main.dart';
import 'dart:io';

class NotificationService {
  static Future<void> initializeNotifications() async {
    await AwesomeNotifications().initialize(
        kIsWeb || Platform.isIOS ? null : 'resource://drawable/res_app_icon',
        [
          NotificationChannel(
            channelGroupKey: "reminder_channel_group",
            channelKey: "reminder_channel",
            channelName: "Chores Reminder",
            channelDescription: "Reminder channel",
            defaultColor: Colors.transparent,
            ledColor: Colors.white,
            importance: NotificationImportance.Default,
            defaultPrivacy: NotificationPrivacy.Public,
            defaultRingtoneType: DefaultRingtoneType.Notification,
            locked: true,
            enableVibration: true,
            playSound: true,
            criticalAlerts: false,
          )
        ],
        channelGroups: [
          NotificationChannelGroup(
              channelGroupKey: "reminder_channel_group",
              channelGroupName: "Reminders")
        ],
        debug: kDebugMode);

    await AwesomeNotifications().isNotificationAllowed().then((allowed) async {
      if (!allowed) {
        await AwesomeNotifications().requestPermissionToSendNotifications();
      }
    });

    AwesomeNotifications().setListeners(
        onActionReceivedMethod: onActionReceivedMethod,
        onNotificationCreatedMethod: onNotificationCreatedMethod,
        onNotificationDisplayedMethod: onNotificationDisplayedMethod,
        onDismissActionReceivedMethod: onDismissActionReceivedMethod);
  }

  /// Use this method to detect when a new notification or a schedule is created
  @pragma("vm:entry-point")
  static Future<void> onNotificationCreatedMethod(
      ReceivedNotification receivedNotification) async {
    debugPrint("notification created");
    final payload = receivedNotification.payload ?? {};
    if (payload["navigate"] == "true") {
      // Unwind to the root route, which is Wrapper: it already shows the
      // right screen for this account. Pushing another NavBar would stack a
      // second copy on top of the live one.
      MyApp.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
  }

  /// Use this method to detect every time that a new notification is displayed
  @pragma("vm:entry-point")
  static Future<void> onNotificationDisplayedMethod(
      ReceivedNotification receivedNotification) async {
    debugPrint("notification displayed");
  }

  /// Use this method to detect if the user dismissed a notification
  @pragma("vm:entry-point")
  static Future<void> onDismissActionReceivedMethod(
      ReceivedAction receivedAction) async {
    debugPrint("notification dismissed action");
  }

  /// Use this method to detect when the user taps on a notification or action button
  @pragma("vm:entry-point")
  static Future<void> onActionReceivedMethod(
      ReceivedAction receivedAction) async {
    debugPrint("notification action");

    // The reminder is about this week's chores, which is what the root route
    // shows. (This used to push '/notification-page', a route the app never
    // defined, so tapping a reminder threw.)
    MyApp.navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  /// Replaces all scheduled reminders with one per entry in [weekdays]
  /// (1 = Monday … 7 = Sunday). An empty list just turns them off.
  ///
  /// Never throws: a reminder that cannot be scheduled must not keep the
  /// setting that triggered it from being applied.
  static Future<void> replaceReminders({
    required final List<int> weekdays,
    required final String title,
    required final String body,
  }) async {
    try {
      await AwesomeNotifications().cancelAllSchedules();
      for (final weekday in weekdays) {
        await _scheduleReminder(title: title, body: body, weekday: weekday);
      }
    } catch (e) {
      debugPrint("Scheduling reminders failed: $e");
    }
  }

  static Future<void> _scheduleReminder({
    required final String title,
    required final String body,
    required final int weekday,
  }) async {
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        // One id per weekday. Random ids could collide, and a second
        // notification with the same id silently replaces the first.
        id: weekday,
        channelKey: "reminder_channel",
        title: title,
        body: body,
        category: NotificationCategory.Reminder,
        wakeUpScreen: true,
        backgroundColor: Colors.transparent,
        icon: kIsWeb || Platform.isIOS
            ? null
            : 'resource://drawable/res_app_icon',
      ),
      schedule: NotificationCalendar(
        minute: 0,
        hour: 12,
        second: 0,
        weekday: weekday,
        preciseAlarm: false,
        allowWhileIdle: true,
        timeZone: await AwesomeNotifications().getLocalTimeZoneIdentifier(),
        repeats: true,
      ),
    );
  }
}
