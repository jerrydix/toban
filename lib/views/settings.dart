import 'package:chores/member_manager.dart';
import 'package:chores/data/session.dart';
import 'package:chores/utils/notification_list.dart';
import 'package:chores/data/userprefs.dart';
import 'package:chores/utils/chore_assigner.dart';
import 'package:chores/views/role_task_settings.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:settings_ui/settings_ui.dart';
import '../l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';
import '../data/wg_repository.dart';
import '../utils/app_version.dart';
import '../utils/busy.dart';
import '../native/controls.dart';
import '../native/native_view.dart';
import '../widgets/adaptive.dart';

class Settings extends StatefulWidget {
  const Settings({super.key});

  @override
  State<StatefulWidget> createState() => _SettingsState();
}

enum Intervals { onceBegin, onceMiddle, onceEnd, twice, every }

/// The weekdays (1 = Monday … 7 = Sunday) a reminder schedule fires on.
List<int> reminderWeekdays(Intervals interval) => switch (interval) {
      Intervals.onceBegin => const [1],
      Intervals.onceMiddle => const [3],
      Intervals.onceEnd => const [6],
      Intervals.twice => const [2, 5],
      Intervals.every => const [1, 2, 3, 4, 5, 6, 7],
    };

/// In the order in which [UserPreferences.setLanguage] numbers them.
const _languages = [
  (value: 'en', label: 'English', hint: null),
  (value: 'de', label: 'Deutsch', hint: null),
  (value: 'ru', label: 'Русский', hint: null),
  (value: 'zh', label: '中文（简体）', hint: null),
  (value: 'el', label: 'Ελληνικά', hint: null),
];

/// The title of a row, with what is currently chosen at the end of it, or below
/// it when both do not fit next to each other.
class _TitleWithChoice extends StatelessWidget {
  const _TitleWithChoice({required this.title, required this.choice});

  final Widget title;
  final Widget choice;

  @override
  Widget build(BuildContext context) => OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        spacing: 12,
        overflowSpacing: 2,
        children: [
          title,
          DefaultTextStyle.merge(
            style: TextStyle(
                color: SettingsTheme.of(context).themeData.trailingTextColor),
            child: choice,
          ),
        ],
      );
}

class _SettingsState extends State<Settings> {
  Future<void> _setActive(bool value) async {
    final saved = await _save(MemberManager.instance.updateActive(value));
    if (!saved || !mounted) return;
    await _syncReminders();
    if (mounted) setState(() {});
  }

  Future<void> _setNotifications(bool value) async {
    // Saved first, so leaving the page early cannot make the switch disagree
    // with what is actually scheduled.
    await UserPreferences.setNotificationsBool(value);
    if (!mounted) return;
    await _syncReminders();
    if (mounted) setState(() {});
  }

  Future<void> _setInterval(Intervals value) async {
    await UserPreferences.setNotificationInterval(value.index);
    if (!mounted) return;
    await _syncReminders();
    if (mounted) setState(() {});
  }

  Future<void> _setTheme(ThemeMode value) async {
    MyApp.of(context).setTheme(value);
    await UserPreferences.setTheme(value.index);
    if (mounted) setState(() {});
  }

  Future<void> _setLanguage(String value) async {
    MyApp.of(context).setLocale(Locale(value));
    await UserPreferences.setLanguage(
        _languages.indexWhere((language) => language.value == value));
    if (mounted) setState(() {});
  }

  Future<void> _setAlgorithm(AssignmentAlgorithm value) async {
    await _save(MemberManager.instance.updateAlgorithm(value));
    if (mounted) setState(() {});
  }

  final Uri _ghurl = Uri.parse('https://github.com/jerrydix');
  final Uri _itchurl = Uri.parse('https://chernogop.itch.io/');
  final Uri _linkedinurl =
      Uri.parse('https://www.linkedin.com/in/jeremy-dix-805215235/');

  TextSpan makeLink(String name, Uri uri) {
    return TextSpan(
      text: '$name\n',
      style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          decoration: TextDecoration.underline),
      recognizer: TapGestureRecognizer()
        ..onTap = () {
          launchUrl(uri);
        },
    );
  }

  Future openAboutDialog() => showDialog(
      context: context,
      builder: (context) {
        return AboutDialog(
          applicationIcon: const Image(
            image: AssetImage('assets/logo.png'),
            width: 55,
            height: 55,
          ),
          applicationName: 'toban',
          applicationVersion: kAppVersion,
          children: <Widget>[
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                      text: 'Developed by Jeremy Dix\n\n',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                      )),
                  makeLink('GitHub', _ghurl),
                  makeLink('Itch.io', _itchurl),
                  makeLink('LinkedIn', _linkedinurl),
                ],
              ),
            ),
          ],
        );
      });

  Future<void> _logout() async {
    final loc = AppLocalizations.of(context)!;
    if (!await confirm(context, title: loc.logout_t) || !mounted) return;
    // Unwind to the root route instead of pushing a login page over
    // everything: Wrapper lives there and shows the login page itself once the
    // session is gone.
    Navigator.of(context).popUntil((route) => route.isFirst);
    Session.signOut();
  }

  Future<void> _leave() async {
    final loc = AppLocalizations.of(context)!;
    if (!await confirm(context, title: loc.leave_wg_t) || !mounted) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await runWithSpinner(context, WgRepository.leave);
    } catch (e) {
      debugPrint('Leaving the WG failed: $e');
      messenger.showSnackBar(SnackBar(content: Text(loc.something_wrong)));
      return;
    }
    // Close the settings: Wrapper, underneath, has already switched to
    // WGSelection.
    navigator.popUntil((route) => route.isFirst);
  }

  /// Brings the scheduled reminders in line with the saved settings.
  Future<void> _syncReminders() {
    final loc = AppLocalizations.of(context)!;
    final wanted = UserPreferences.getNotificationsBool() &&
        MemberManager.instance.active;
    final interval =
        Intervals.values[UserPreferences.getNotificationInterval()];
    return NotificationService.replaceReminders(
      weekdays: wanted ? reminderWeekdays(interval) : const [],
      title: loc.n_title,
      body: loc.n_text,
    );
  }

  /// Waits for [change] and tells the user if it could not be saved.
  Future<bool> _save(Future<void> change) async {
    final messenger = ScaffoldMessenger.of(context);
    final loc = AppLocalizations.of(context)!;
    try {
      await change;
      return true;
    } catch (e) {
      debugPrint('Saving a setting failed: $e');
      messenger.showSnackBar(SnackBar(content: Text(loc.not_saved)));
      return false;
    }
  }

  Future<void> openRoleTaskSettings() async {
    Route route = MaterialPageRoute(builder: (context) => RoleTaskSettings());
    await Navigator.push(context, route);
    if (!mounted) return;
    setState(() {});
  }

  /// A row that shows what is currently chosen, and lets the user pick something
  /// else.
  SettingsTile _choiceTile<T>({
    required IconData icon,
    required String title,
    required List<Choice<T>> choices,
    required T? chosen,
    required void Function(T value) onChosen,
  }) {
    final choice = Text([
      for (final choice in choices)
        if (choice.value == chosen) choice.label
    ].join());
    void pick(BuildContext row) => pickOne(
          row,
          title: title,
          choices: choices,
          chosen: chosen,
          onChosen: (value) {
            if (mounted) onChosen(value);
          },
        );

    if (!hasNativeControls(context)) {
      return SettingsTile.navigation(
        leading: Icon(icon),
        title: Text(title),
        value: choice,
        onPressed: pick,
      );
    }
    // Given these separately, the package would cut the choice off at half of
    // the row, and put the arrow right behind it instead of at the end.
    return SettingsTile(
      leading: Icon(icon),
      title: Row(
        children: [
          Expanded(child: _TitleWithChoice(title: Text(title), choice: choice)),
          Padding(
            // Where the package has the arrows of the other rows.
            padding: const EdgeInsetsDirectional.only(start: 6, end: 2),
            child: Icon(
              CupertinoIcons.chevron_up_chevron_down,
              size: MediaQuery.textScalerOf(context).scale(18),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      onPressed: pick,
    );
  }

  /// A row with something to turn on and off.
  SettingsTile _switchTile({
    required IconData icon,
    required String title,
    required bool value,
    required Future<void> Function(bool value) onChanged,
  }) {
    if (!hasNativeControls(context)) {
      return SettingsTile.switchTile(
        leading: Icon(icon),
        title: Text(title),
        initialValue: value,
        onToggle: onChanged,
      );
    }
    // The package would draw the switch of older iOS versions. In here the
    // other one can go up to the edges of the row, the text keeps its distance.
    final distance = MediaQuery.textScalerOf(context).scale(12.5);
    return SettingsTile(
      leading: Icon(icon),
      titlePadding: const EdgeInsetsDirectional.only(end: 4),
      title: Row(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: distance),
              child: Text(title),
            ),
          ),
          NativeSwitch(value: value, onChanged: onChanged, label: title),
        ],
      ),
    );
  }

  SettingsSection _section(String title, List<SettingsTile> tiles) =>
      SettingsSection(
        title: Text(title,
            style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        tiles: tiles,
      );

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final manager = MemberManager.instance;
    final notifications = UserPreferences.getNotificationsBool();
    final theme = ThemeMode.values[UserPreferences.getTheme()];
    final looksDark = theme == ThemeMode.dark ||
        theme == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    // Until a language is picked the app follows the system. Show which one
    // that turned out to be, without saving it as if it had been chosen.
    final language = UserPreferences.getLanguage();

    final colors = Theme.of(context).colorScheme;
    final settingsTheme = SettingsThemeData(
      settingsListBackground: colors.surface,
      settingsSectionBackground: colors.surfaceContainer,
      // Android takes these from the colour scheme anyway, iPhones would get
      // the greys of iOS.
      settingsTileTextColor: colors.onSurface,
      leadingIconsColor: colors.onSurfaceVariant,
      trailingTextColor: colors.onSurfaceVariant,
      tileHighlightColor: colors.secondaryContainer,
      dividerColor: colors.outlineVariant,
    );

    return SelectionArea(
      child: Scaffold(
        appBar: pageBar(
          context,
          title: Text(loc.settings),
          actions: [BarButton.text(label: loc.logout, onPressed: _logout)],
        ),
        body: SettingsList(
          darkTheme: settingsTheme,
          lightTheme: settingsTheme,
          sections: [
            _section(loc.options, [
              _switchTile(
                icon: manager.active
                    ? Icons.check_circle
                    : Icons.check_circle_outline,
                title: loc.active,
                value: manager.active,
                onChanged: _setActive,
              ),
              _choiceTile<ThemeMode>(
                icon: looksDark ? Icons.dark_mode : Icons.light_mode,
                title: loc.theme,
                choices: [
                  (value: ThemeMode.system, label: loc.sys, hint: null),
                  (value: ThemeMode.light, label: loc.light, hint: null),
                  (value: ThemeMode.dark, label: loc.dark, hint: null),
                ],
                chosen: theme,
                onChosen: _setTheme,
              ),
              _choiceTile<String>(
                icon: Icons.language,
                title: loc.language,
                choices: _languages,
                chosen: language == -1
                    ? Localizations.localeOf(context).languageCode
                    : _languages[language].value,
                onChosen: _setLanguage,
              ),
              _switchTile(
                icon: notifications
                    ? Icons.notifications_on
                    : Icons.notifications_off,
                title: loc.notEnable,
                value: notifications,
                onChanged: _setNotifications,
              ),
              _choiceTile<Intervals>(
                icon: Icons.notifications,
                title: loc.notInterval,
                choices: [
                  (value: Intervals.onceBegin, label: loc.monday, hint: null),
                  (value: Intervals.onceMiddle, label: loc.friday, hint: null),
                  (value: Intervals.onceEnd, label: loc.sunday, hint: null),
                  (value: Intervals.twice, label: loc.twice, hint: null),
                  (value: Intervals.every, label: loc.every, hint: null),
                ],
                chosen:
                    Intervals.values[UserPreferences.getNotificationInterval()],
                onChosen: _setInterval,
              ),
            ]),
            _section(loc.wg_settings, [
              SettingsTile.navigation(
                leading: const Icon(Icons.logout),
                title: Text(loc.leave_wg),
                onPressed: (_) => _leave(),
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.view_list_rounded),
                title: Text(loc.role_task_settings),
                onPressed: (_) => openRoleTaskSettings(),
              ),
              _choiceTile<AssignmentAlgorithm>(
                icon: Icons.swap_horiz,
                title: loc.algo_settings,
                choices: [
                  (
                    value: AssignmentAlgorithm.rotating,
                    label: loc.algo_rotating,
                    hint: loc.algo_rotating_desc
                  ),
                  (
                    value: AssignmentAlgorithm.fixed,
                    label: loc.algo_fixed,
                    hint: loc.algo_fixed_desc
                  ),
                  (
                    value: AssignmentAlgorithm.random,
                    label: loc.algo_random,
                    hint: loc.algo_random_desc
                  ),
                ],
                chosen: manager.algorithm,
                onChosen: _setAlgorithm,
              ),
            ]),
            _section(loc.info, [
              SettingsTile.navigation(
                leading: const Icon(Icons.info_outline),
                title: Text(loc.about),
                onPressed: (_) => openAboutDialog(),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
