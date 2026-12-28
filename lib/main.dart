import 'package:chores/utils/notification_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'l10n/app_localizations.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'app_router.dart';
import 'data/backend.dart';
import 'data/browser.dart';
import 'data/session.dart';
import 'data/userprefs.dart';
import 'utils/brand_colors.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Addresses like /overview instead of /#/overview. The server knows them, see
  // pocketbase/pb_hooks/server.pb.js.
  usePathUrlStrategy();
  // Brings back the session, which decides what the first screen is.
  await connectBackend();
  await Session.rememberPicture();
  // Always taken, so that it leaves the address bar.
  Session.answer = takeAnswer();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Notifications are initialised after the first frame (see MyAppState) so
  // the permission request can never block startup. Awaiting it here — before
  // runApp — was what left Android stuck on the splash screen.
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  State<StatefulWidget> createState() => MyAppState();

  static MyAppState of(BuildContext context) =>
      context.findAncestorStateOfType<MyAppState>()!;
}

class MyAppState extends State<MyApp> {
  final _router = AppRouter(navigatorKey: MyApp.navigatorKey);
  ThemeMode? _themeMode;
  Locale? _locale;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    // Defer notification setup (and its permission prompt) until after the
    // UI is on screen, and never let it throw into startup.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await NotificationService.initializeNotifications();
      } catch (e) {
        debugPrint('Notification init failed: $e');
      }
    });
  }

  Future<void> _loadPreferences() async {
    await UserPreferences.init();
    ThemeMode? themeMode;
    Locale? locale;
    switch (UserPreferences.getLanguage()) {
      case 0: locale = const Locale('en'); break;
      case 1: locale = const Locale('de'); break;
      case 2: locale = const Locale('ru'); break;
      case 3: locale = const Locale('zh'); break;
      case 4: locale = const Locale('el'); break;
    }
    switch (UserPreferences.getTheme()) {
      case 0: themeMode = ThemeMode.system; break;
      case 1: themeMode = ThemeMode.light; break;
      case 2: themeMode = ThemeMode.dark; break;
    }
    if (mounted) {
      setState(() {
        _locale = locale;
        _themeMode = themeMode;
      });
    }
  }

  void setTheme(ThemeMode? themeMode) {
    setState(() {
      _themeMode = themeMode;
    });
  }

  /// [scheme] holds the colours of the phone, if it has any.
  ThemeData setThemeData(ColorScheme? scheme, Brightness brightness) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme ?? brandScheme(brightness),
    );
  }

  void setLocale(Locale? value) {
    setState(() {
      _locale = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
        builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
      return MaterialApp.router(
        title: 'toban',
        theme: setThemeData(lightDynamic, Brightness.light),
        darkTheme: setThemeData(darkDynamic, Brightness.dark),
        themeMode: _themeMode,
        routerConfig: _router.config,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: _locale,
      );
    });
  }
}
