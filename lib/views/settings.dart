import 'package:chores/member_manager.dart';
import 'package:chores/data/session.dart';
import 'package:chores/utils/notification_list.dart';
import 'package:chores/data/userprefs.dart';
import 'package:chores/utils/chore_assigner.dart';
import 'package:chores/views/role_task_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:settings_ui/settings_ui.dart';
import '../l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';
import '../data/wg_repository.dart';
import '../utils/app_version.dart';
import '../utils/busy.dart';
import '../widgets/native_switch.dart';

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

enum Themes { system, light, dark }

enum Languages { en, de, ru, zh, el }

enum AlgorithmChoice { rotating, fixed, random }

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
  bool? currentNotificationValue;
  Icon? currentNotificationStatus;

  bool? currentActiveValue;
  Icon? currentActiveIcon;

  Text? currentInterval;
  Text? currentIntervalValue;

  Text? currentTheme;
  Text? currentThemeValue;
  ThemeMode? currentThemeMode;
  Icon? currentThemeIcon;

  Text? currentLanguage;
  Text? currentLanguageValue;
  Locale? currentLocale;

  Intervals? _character;
  Themes? _theme;
  Languages? _language;
  AlgorithmChoice? _algorithm;

  void init() {
    currentNotificationValue = UserPreferences.getNotificationsBool();
    currentActiveValue = MemberManager.instance.active;
    if (currentActiveValue!) {
      currentActiveIcon = const Icon(Icons.check_circle);
    } else {
      currentActiveIcon = const Icon(Icons.check_circle_outline);
    }
    if (currentNotificationValue!) {
      currentNotificationStatus = const Icon(Icons.notifications_on);
    } else {
      currentNotificationStatus = const Icon(Icons.notifications_off);
    }

    switchCurrentNotificationValue();
    switchCurrentThemeValue();
    switchCurrentLanguageValue();
    _algorithm = _algorithmChoiceFromManager();
  }

  AlgorithmChoice _algorithmChoiceFromManager() {
    switch (MemberManager.instance.algorithm) {
      case AssignmentAlgorithm.fixed:
        return AlgorithmChoice.fixed;
      case AssignmentAlgorithm.random:
        return AlgorithmChoice.random;
      default:
        return AlgorithmChoice.rotating;
    }
  }

  void switchCurrentNotificationValue() {
    switch (UserPreferences.getNotificationInterval()) {
      case 0:
        {
          currentInterval = currentIntervalValue = Text(AppLocalizations.of(context)!.monday);
          _character = Intervals.onceBegin;
          break;
        }
      case 1:
        {
          currentInterval = currentIntervalValue = Text(AppLocalizations.of(context)!.friday);
          _character = Intervals.onceMiddle;
          break;
        }
      case 2:
        {
          currentInterval = currentIntervalValue = Text(AppLocalizations.of(context)!.sunday);
          _character = Intervals.onceEnd;
          break;
        }
      case 3:
        {
          currentInterval = currentIntervalValue = Text(AppLocalizations.of(context)!.twice);
          _character = Intervals.twice;
          break;
        }
      case 4:
        {
          currentInterval = currentIntervalValue = Text(AppLocalizations.of(context)!.every);
          _character = Intervals.every;
          break;
        }
    }
  }

  void switchCurrentThemeValue() {
    switch (UserPreferences.getTheme()) {
      case 0:
        {
          currentThemeMode = ThemeMode.system;
          currentTheme =
              currentThemeValue = Text(AppLocalizations.of(context)!.sys);
          if (MediaQuery.of(context).platformBrightness == Brightness.dark) {
            currentThemeIcon = const Icon(Icons.dark_mode);
          } else {
            currentThemeIcon = const Icon(Icons.light_mode);
          }
          _theme = Themes.system;
          break;
        }
      case 1:
        {
          currentThemeMode = ThemeMode.light;
          currentTheme =
              currentThemeValue = Text(AppLocalizations.of(context)!.light);
          currentThemeIcon = const Icon(Icons.light_mode);
          _theme = Themes.light;
          break;
        }
      case 2:
        {
          currentThemeMode = ThemeMode.dark;
          currentTheme =
              currentThemeValue = Text(AppLocalizations.of(context)!.dark);
          currentThemeIcon = const Icon(Icons.dark_mode);
          _theme = Themes.dark;
          break;
        }
    }
  }

  void switchCurrentLanguageValue() {
    // Until a language is picked the app follows the system. Show which one
    // that turned out to be, without saving it as if it had been chosen.
    int language = UserPreferences.getLanguage();
    if (language == -1) {
      final current = Localizations.localeOf(context).languageCode;
      language = Languages.values.indexWhere((l) => l.name == current);
    }
    switch (language) {
      case 0:
        {
          currentLanguage = currentLanguageValue = const Text('English');
          currentLocale = const Locale('en');
          _language = Languages.en;
          break;
        }
      case 1:
        {
          currentLanguage = currentLanguageValue = const Text('Deutsch');
          currentLocale = const Locale('de');
          _language = Languages.de;
          break;
        }
      case 2:
        {
          currentLanguage = currentLanguageValue = const Text('Русский');
          currentLocale = const Locale('ru');
          _language = Languages.ru;
          break;
        }
      case 3:
        {
          currentLanguage = currentLanguageValue = const Text('中文（简体）');
          currentLocale = const Locale('zh');
          _language = Languages.zh;
          break;
        }
      case 4:
        {
          currentLanguage = currentLanguageValue = const Text('Ελληνικά');
          currentLocale = const Locale('el');
          _language = Languages.el;
          break;
        }
    }
  }

  Future openIntervalDialog() {
    switchCurrentNotificationValue();
    return showDialog(
      barrierDismissible: true,
      //animationType: DialogTransitionType.fade,
      //duration: const Duration(milliseconds: 300),
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                AppLocalizations.of(context)!.notInterval,
                style: const TextStyle(fontSize: 20),
              ),
              actions: [
                RadioGroup<Intervals>(
                  groupValue: _character,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      switch (value) {
                        case Intervals.onceBegin:
                          currentInterval = Text(AppLocalizations.of(context)!.monday);
                          break;
                        case Intervals.onceMiddle:
                          currentInterval = Text(AppLocalizations.of(context)!.friday);
                          break;
                        case Intervals.onceEnd:
                          currentInterval = Text(AppLocalizations.of(context)!.sunday);
                          break;
                        case Intervals.twice:
                          currentInterval = Text(AppLocalizations.of(context)!.twice);
                          break;
                        case Intervals.every:
                          currentInterval = Text(AppLocalizations.of(context)!.every);
                          break;
                      }
                      _character = value;
                    });
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RadioListTile<Intervals>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.monday),
                          value: Intervals.onceBegin),
                      RadioListTile<Intervals>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.friday),
                          value: Intervals.onceMiddle),
                      RadioListTile<Intervals>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.sunday),
                          value: Intervals.onceEnd),
                      RadioListTile<Intervals>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.twice),
                          value: Intervals.twice),
                      RadioListTile<Intervals>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.every),
                          value: Intervals.every),
                    ],
                  ),
                ),
                TextButton(
                    onPressed: () async {
                      switch (_character) {
                        case Intervals.onceBegin:
                          {
                            await UserPreferences.setNotificationInterval(0);
                            break;
                          }
                        case Intervals.onceMiddle:
                          {
                            await UserPreferences.setNotificationInterval(1);
                            break;
                          }
                        case Intervals.onceEnd:
                          {
                            await UserPreferences.setNotificationInterval(2);
                            break;
                          }
                        case Intervals.twice:
                          {
                            await UserPreferences.setNotificationInterval(3);
                            break;
                          }
                        case Intervals.every:
                          {
                            await UserPreferences.setNotificationInterval(4);
                            break;
                          }
                        case null:
                          throw Exception("Interval is null");
                      }
                      await _syncReminders();
                      if (!context.mounted) return;
                      this.setState(() {
                        currentIntervalValue = currentInterval;
                      });
                      Navigator.pop(context);
                    },
                    child: Text(AppLocalizations.of(context)!.confirm)),
              ],
            );
          },
        );
      },
    );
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

  Future openLogoutDialog() => showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            AppLocalizations.of(context)!.logout_t,
            style: const TextStyle(fontSize: 20),
          ),
          actions: [
            TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: Text(AppLocalizations.of(context)!.cancel)),
            TextButton(
                onPressed: () {
                  // Unwind to the root route instead of pushing a login
                  // page over everything: Wrapper lives there and shows the
                  // login page itself once the session is gone. This closes
                  // the confirmation dialog on the way.
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  Session.signOut();
                },
                child: Text(AppLocalizations.of(context)!.confirm)),
          ],
        );
      });

  Future openThemeDialog() {
    switchCurrentThemeValue();
    return showDialog(
      barrierDismissible: true,
      //animationType: DialogTransitionType.fade,
      //duration: const Duration(milliseconds: 300),
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                AppLocalizations.of(context)!.theme,
                style: const TextStyle(fontSize: 20),
              ),
              actions: [
                RadioGroup<Themes>(
                  groupValue: _theme,
                  onChanged: (value) {
                    if (value == null) return;
                    switch (value) {
                      case Themes.system:
                        currentThemeMode = ThemeMode.system;
                        break;
                      case Themes.light:
                        currentThemeMode = ThemeMode.light;
                        break;
                      case Themes.dark:
                        currentThemeMode = ThemeMode.dark;
                        break;
                    }
                    setState(() {
                      switch (value) {
                        case Themes.system:
                          currentTheme = Text(AppLocalizations.of(context)!.sys);
                          break;
                        case Themes.light:
                          currentTheme = Text(AppLocalizations.of(context)!.light);
                          break;
                        case Themes.dark:
                          currentTheme = Text(AppLocalizations.of(context)!.dark);
                          break;
                      }
                      _theme = value;
                    });
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RadioListTile<Themes>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.sys),
                          value: Themes.system),
                      RadioListTile<Themes>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.light),
                          value: Themes.light),
                      RadioListTile<Themes>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: Text(AppLocalizations.of(context)!.dark),
                          value: Themes.dark),
                    ],
                  ),
                ),
                TextButton(
                    onPressed: () {
                      switch (_theme) {
                        case Themes.system:
                          {
                            UserPreferences.setTheme(0);
                            break;
                          }
                        case Themes.light:
                          {
                            UserPreferences.setTheme(1);
                            break;
                          }
                        case Themes.dark:
                          {
                            UserPreferences.setTheme(2);
                            break;
                          }
                        case null:
                          throw Exception("Theme is null");
                      }
                      this.setState(() {
                        currentThemeValue = currentTheme;
                        if (MediaQuery.of(context).platformBrightness ==
                            Brightness.dark &&
                            currentThemeMode == ThemeMode.system ||
                            currentThemeMode == ThemeMode.dark) {
                          currentThemeIcon = const Icon(Icons.dark_mode);
                        } else {
                          currentThemeIcon = const Icon(Icons.light_mode);
                        }
                      });
                      MyApp.of(context).setTheme(currentThemeMode);
                      Navigator.pop(context);
                    },
                    child: Text(AppLocalizations.of(context)!.confirm)),
              ],
            );
          },
        );
      },
    );
  }

  Future openLanguageDialog() {
    switchCurrentLanguageValue();
    return showDialog(
      barrierDismissible: true,
      //animationType: DialogTransitionType.fade,
      //duration: const Duration(milliseconds: 300),
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                AppLocalizations.of(context)!.language,
                style: const TextStyle(fontSize: 20),
              ),
              actions: [
                RadioGroup<Languages>(
                  groupValue: _language,
                  onChanged: (value) {
                    if (value == null) return;
                    switch (value) {
                      case Languages.en:
                        currentLocale = const Locale('en');
                        break;
                      case Languages.de:
                        currentLocale = const Locale('de');
                        break;
                      case Languages.ru:
                        currentLocale = const Locale('ru');
                        break;
                      case Languages.zh:
                        currentLocale = const Locale('zh');
                        break;
                      case Languages.el:
                        currentLocale = const Locale('el');
                        break;
                    }
                    setState(() {
                      switch (value) {
                        case Languages.en:
                          currentLanguage = const Text("English");
                          break;
                        case Languages.de:
                          currentLanguage = const Text("Deutsch");
                          break;
                        case Languages.ru:
                          currentLanguage = const Text("Русский");
                          break;
                        case Languages.zh:
                          currentLanguage = const Text("中文（简体）");
                          break;
                        case Languages.el:
                          currentLanguage = const Text("Ελληνικά");
                          break;
                      }
                      _language = value;
                    });
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RadioListTile<Languages>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: const Text("English"),
                          value: Languages.en),
                      RadioListTile<Languages>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: const Text("Deutsch"),
                          value: Languages.de),
                      RadioListTile<Languages>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: const Text("Русский"),
                          value: Languages.ru),
                      RadioListTile<Languages>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: const Text("中文（简体）"),
                          value: Languages.zh),
                      RadioListTile<Languages>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          title: const Text("Ελληνικά"),
                          value: Languages.el),
                    ],
                  ),
                ),
                TextButton(
                    onPressed: () async {
                      switch (_language) {
                        case Languages.en:
                          {
                            await UserPreferences.setLanguage(0);
                            break;
                          }
                        case Languages.de:
                          {
                            await UserPreferences.setLanguage(1);
                            break;
                          }
                        case Languages.ru:
                          {
                            await UserPreferences.setLanguage(2);
                            break;
                          }
                        case Languages.zh:
                          {
                            await UserPreferences.setLanguage(3);
                            break;
                          }
                        case Languages.el:
                          {
                            await UserPreferences.setLanguage(4);
                            break;
                          }
                        case null:
                          throw Exception("Language is null");
                      }
                      if (!context.mounted) return;
                      MyApp.of(context).setLocale(currentLocale);
                      this.setState(() {
                        currentLanguageValue = currentLanguage;
                      });
                      Navigator.pop(context);
                    },
                    child: Text(AppLocalizations.of(context)!.confirm)),
              ],
            );
          },
        );
      },
    );
  }

  Future openLeaveDialog() => showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            AppLocalizations.of(context)!.leave_wg_t,
            style: const TextStyle(fontSize: 20),
          ),
          actions: [
            TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: Text(AppLocalizations.of(context)!.cancel)),
            TextButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  final failed = AppLocalizations.of(context)!.something_wrong;
                  try {
                    await runWithSpinner(context, WgRepository.leave);
                  } catch (e) {
                    debugPrint('Leaving the WG failed: $e');
                    messenger.showSnackBar(SnackBar(content: Text(failed)));
                    return;
                  }

                  // Close the dialog and the settings: Wrapper, underneath,
                  // has already switched to WGSelection.
                  navigator.popUntil((route) => route.isFirst);
                },
                child: Text(AppLocalizations.of(context)!.confirm)),
          ],
        );
      });

  /// Brings the scheduled reminders in line with the saved settings.
  Future<void> _syncReminders() {
    final loc = AppLocalizations.of(context)!;
    final wanted = UserPreferences.getNotificationsBool() &&
        MemberManager.instance.active;
    // Read back from the preferences: _character also changes while the
    // schedule dialog is open and keeps that value when it is dismissed.
    final interval =
        Intervals.values[UserPreferences.getNotificationInterval()];
    return NotificationService.replaceReminders(
      weekdays: wanted ? reminderWeekdays(interval) : const [],
      title: loc.n_title,
      body: loc.n_text,
    );
  }

  Future<void> openAlgorithmDialog() async {
    final loc = AppLocalizations.of(context)!;
    AlgorithmChoice? selection = _algorithm;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(loc.algo_settings),
          actions: [
            RadioGroup<AlgorithmChoice>(
              groupValue: selection,
              onChanged: (v) {
                if (v == null) return;
                setDialog(() => selection = v);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioListTile<AlgorithmChoice>(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28)),
                    title: Text(loc.algo_rotating),
                    subtitle: Text(loc.algo_rotating_desc,
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(ctx).colorScheme.outline)),
                    value: AlgorithmChoice.rotating,
                  ),
                  RadioListTile<AlgorithmChoice>(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28)),
                    title: Text(loc.algo_fixed),
                    subtitle: Text(loc.algo_fixed_desc,
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(ctx).colorScheme.outline)),
                    value: AlgorithmChoice.fixed,
                  ),
                  RadioListTile<AlgorithmChoice>(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28)),
                    title: Text(loc.algo_random),
                    subtitle: Text(loc.algo_random_desc,
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(ctx).colorScheme.outline)),
                    value: AlgorithmChoice.random,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () async {
                if (selection == null) return;
                AssignmentAlgorithm algo;
                switch (selection!) {
                  case AlgorithmChoice.fixed:
                    algo = AssignmentAlgorithm.fixed;
                    break;
                  case AlgorithmChoice.random:
                    algo = AssignmentAlgorithm.random;
                    break;
                  default:
                    algo = AssignmentAlgorithm.rotating;
                }
                final saved =
                    await _save(MemberManager.instance.updateAlgorithm(algo));
                if (!ctx.mounted) return;
                if (saved) setState(() => _algorithm = selection);
                Navigator.of(ctx).pop();
              },
              child: Text(loc.confirm),
            ),
          ],
        ),
      ),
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

  bool get _onIPhone =>
      !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS;

  /// A row that opens a dialog and shows what is currently chosen there.
  SettingsTile _choiceTile({
    required Widget? leading,
    required String title,
    required Widget? choice,
    required VoidCallback onPressed,
  }) {
    // On iPhones the package gives the choice half of the row, cuts it off
    // there, and puts the arrow right behind it instead of at the end.
    final inTitle = _onIPhone && choice != null;
    return SettingsTile.navigation(
      leading: leading,
      title: inTitle
          ? _TitleWithChoice(title: Text(title), choice: choice)
          : Text(title),
      value: inTitle ? null : choice,
      onPressed: (_) => onPressed(),
    );
  }

  /// A row with something to turn on and off.
  SettingsTile _switchTile({
    required Widget? leading,
    required String title,
    required bool value,
    required Future<void> Function(bool value) onChanged,
  }) {
    if (!_onIPhone) {
      return SettingsTile.switchTile(
        leading: leading,
        title: Text(title),
        initialValue: value,
        onToggle: onChanged,
      );
    }
    // The package would draw the switch of older iOS versions. In here the
    // other one can go up to the edges of the row, the text keeps its distance.
    final distance = MediaQuery.textScalerOf(context).scale(12.5);
    return SettingsTile(
      leading: leading,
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

  @override
  Widget build(BuildContext context) {
    init();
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
    return SelectionArea(child: Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.settings),
        actions: <Widget>[
          Padding(
            // Ends the text where the cards below end.
            padding: const EdgeInsets.only(right: 4),
            child: TextButton(
              onPressed: openLogoutDialog,
              child: Text(AppLocalizations.of(context)!.logout),
            ),
          ),
        ],
      ),
      body: SettingsList(
        darkTheme: settingsTheme,
        lightTheme: settingsTheme,
        sections: [
          SettingsSection(
            title: Title(
                color: Colors.grey,
                child: Text(AppLocalizations.of(context)!.options, style: TextStyle(color: Theme.of(context).colorScheme.primary))),
            tiles: <SettingsTile>[
              _switchTile(
                value: currentActiveValue!,
                leading: currentActiveIcon,
                title: AppLocalizations.of(context)!.active,
                onChanged: (value) async {
                  final saved =
                      await _save(MemberManager.instance.updateActive(value));
                  if (!saved || !mounted) return;
                  await _syncReminders();
                  if (!context.mounted) return;
                  setState(() {
                    currentActiveValue = value;
                    if (value) {
                        currentActiveIcon = const Icon(Icons.check_circle);
                      } else {
                        currentActiveIcon = const Icon(Icons.check_circle_outline);
                      }
                  });
                }
              ),
              _choiceTile(
                leading: currentThemeIcon,
                title: AppLocalizations.of(context)!.theme,
                choice: currentThemeValue,
                onPressed: openThemeDialog,
              ),
              _choiceTile(
                leading: const Icon(Icons.language),
                title: AppLocalizations.of(context)!.language,
                choice: currentLanguageValue,
                onPressed: openLanguageDialog,
              ),
              _switchTile(
                value: currentNotificationValue!,
                leading: currentNotificationStatus,
                title: AppLocalizations.of(context)!.notEnable,
                onChanged: (value) async {
                  // Saved first, so leaving the page early cannot make the
                  // switch disagree with what is actually scheduled.
                  await UserPreferences.setNotificationsBool(value);
                  if (!mounted) return;
                  await _syncReminders();
                  if (!context.mounted) return;
                  setState(() {
                    currentNotificationValue = value;
                    if (value) {
                      currentNotificationStatus =
                          const Icon(Icons.notifications_active);
                    } else {
                      currentNotificationStatus =
                          const Icon(Icons.notifications_off);
                    }
                  });
                },
              ),
              _choiceTile(
                leading: const Icon(Icons.notifications),
                title: AppLocalizations.of(context)!.notInterval,
                choice: currentIntervalValue,
                onPressed: openIntervalDialog,
              ),
            ],
          ),
          SettingsSection(
              title: Title(
                  color: Colors.grey,
                  child: Text(AppLocalizations.of(context)!.wg_settings, style: TextStyle(color: Theme.of(context).colorScheme.primary))),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  leading: const Icon(Icons.logout),
                  title: Text(AppLocalizations.of(context)!.leave_wg),
                  onPressed: (context) {
                    openLeaveDialog();
                  },
                ),
                SettingsTile.navigation(
                  title: Text(AppLocalizations.of(context)!.role_task_settings),
                  leading: const Icon(Icons.view_list_rounded),
                  onPressed: (context) {
                    openRoleTaskSettings();
                  },
                ),
                _choiceTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: AppLocalizations.of(context)!.algo_settings,
                  choice: Text(_algorithm == null
                      ? ''
                      : _algorithm == AlgorithmChoice.fixed
                          ? AppLocalizations.of(context)!.algo_fixed
                          : _algorithm == AlgorithmChoice.random
                              ? AppLocalizations.of(context)!.algo_random
                              : AppLocalizations.of(context)!.algo_rotating),
                  onPressed: openAlgorithmDialog,
                )
              ]
          ),
          SettingsSection(
              title: Title(
                  color: Colors.grey,
                  child: Text(AppLocalizations.of(context)!.info, style: TextStyle(color: Theme.of(context).colorScheme.primary))),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  leading: const Icon(Icons.info_outline),
                  title: Text(AppLocalizations.of(context)!.about),
                  onPressed: (context) {
                    openAboutDialog();
                  },
                )
              ]),
        ],
      ),
    ),);
  }
}
