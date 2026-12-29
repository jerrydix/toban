import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'data/browser.dart';
import 'data/session.dart';
import 'data/wg_repository.dart';
import 'user_auth/pages/signup.dart';
import 'user_auth/wrapper.dart';
import 'views/profile.dart';
import 'views/role_task_settings.dart';
import 'views/settings.dart';

/// Somewhere in the app one can be. On the web, [path] is its address.
extension type const Place(String path) {
  static const tasks = Place('/');
  static const overview = Place('/overview');
  static const signUp = Place('/signup');
  static const settings = Place('/settings');
  static const profile = Place('/settings/profile');
  static const roles = Place('/settings/roles');

  /// The chores of the housemate with this id.
  Place.flatmate(String id) : this('/flatmates/$id');

  /// Where the link of an invite leads.
  bool get _isInvite => path.startsWith('/join/');

  bool get isTab => this == tasks || this == overview;
  bool get _isSubpageOfSettings => this == profile || this == roles;
  bool get _isInWg =>
      isTab ||
      this == settings ||
      _isSubpageOfSettings ||
      RegExp(r'^/flatmates/\w+$').hasMatch(path);
}

/// An entry in the browser's history: a place, and the one of the entry before
/// it if that is known.
typedef HistoryEntry = ({Place place, Place? from});

/// Knows where the user is, and keeps the browser's address and its back and
/// forward buttons in line with that.
///
/// Opening something adds an entry to the history. Closing it takes the browser
/// back, so that its back button does not lead to what was just closed. Phones
/// have none of this, but the pages are the same there.
class AppRouter extends RouterDelegate<HistoryEntry>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<HistoryEntry> {
  /// [goBack] does what the browser's back button does. Null without a browser.
  AppRouter({
    GlobalKey<NavigatorState>? navigatorKey,
    VoidCallback? goBack = kIsWeb ? goBackInBrowser : null,
  })  : navigatorKey = navigatorKey ?? GlobalKey<NavigatorState>(),
        _goBack = goBack;

  /// Null for a widget that is tested on its own.
  static AppRouter? maybeOf(BuildContext context) =>
      Router.maybeOf(context)?.routerDelegate as AppRouter?;

  static AppRouter of(BuildContext context) => maybeOf(context)!;

  final VoidCallback? _goBack;

  late final config = RouterConfig<HistoryEntry>(
    routerDelegate: this,
    routeInformationProvider: _AddressBar(this),
    routeInformationParser: const _AddressParser(),
    backButtonDispatcher: RootBackButtonDispatcher(),
  );

  @override
  final GlobalKey<NavigatorState> navigatorKey;

  Place _place = Place.tasks;

  /// The tab that is open, if need be below other pages.
  Place _tab = Place.tasks;

  /// What the browser shows. Lags behind [_place] until the next frame.
  HistoryEntry _shown = (place: Place.tasks, from: null);
  bool _addsEntry = false;

  /// Whether the browser is on its way back because this has sent it.
  bool _isGoingBack = false;

  Place get place => _place;

  @override
  HistoryEntry get currentConfiguration => (place: _place, from: _shown.from);

  void open(Place place) {
    if (place == _place) return;
    _addsEntry = true;
    _goTo(place);
  }

  /// To be called after [place] was closed by something else than this.
  void closed(Place place) {
    if (place != _place) return;
    if (place._isSubpageOfSettings) {
      _goTo(Place.settings);
    } else {
      _goTo(place == Place.settings ? _tab : Place.tasks);
    }
  }

  /// Leaves a place that is not for whoever is signed in now.
  void check() {
    if (_place != _allowed(_place)) _goTo(_allowed(_place));
  }

  Place _allowed(Place place) {
    final account = Session.current;
    final isAllowed =
        account == null ? place == Place.signUp : account.wgId != null && place._isInWg;
    return isAllowed ? place : Place.tasks;
  }

  void _goTo(Place place) {
    _place = place;
    if (place.isTab) _tab = place;
    notifyListeners();
  }

  /// The user has pressed back or forward, or entered an address.
  @override
  Future<void> setNewRoutePath(HistoryEntry configuration) {
    // What has opened in the meantime is not what the user wants to leave.
    final wasSent = _isGoingBack && configuration.place == _place;
    _isGoingBack = false;
    _shown = configuration;
    final from = configuration.from;
    // Not a page of its own: whoever has no account yet signs up first.
    if (configuration.place._isInvite) {
      openedInvite = inviteCodeIn(configuration.place.path);
    }
    if (!wasSent && _closePopup()) {
      // That was enough. The browser has left already, so it has to return.
      _addsEntry = true;
    } else {
      if (from != null && from.isTab) _tab = from;
      _goTo(_allowed(configuration.place));
    }
    return SynchronousFuture(null);
  }

  /// Closes the dialog that is open, if there is one.
  bool _closePopup() {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return false;
    late RouteSettings top;
    navigator.popUntil((route) {
      top = route.settings;
      return true;
    });
    if (top is Page || top.name == _place.path) return false;
    navigator.maybePop();
    return true;
  }

  /// Tells the browser with [report] where the user is now.
  void _updateBrowser(
      void Function(HistoryEntry entry, RouteInformationReportingType type) report) {
    final adds = _addsEntry && _place != _shown.place;
    _addsEntry = false;
    if (adds) {
      _shown = (place: _place, from: _shown.place);
      report(_shown, RouteInformationReportingType.navigate);
    } else if (_goBack != null &&
        _place != _shown.place &&
        _place == _shown.from) {
      _shown = (place: _place, from: null); // it says more once it is there
      _isGoingBack = true;
      _goBack();
    } else {
      _shown = (place: _place, from: _shown.from);
      report(_shown, RouteInformationReportingType.neglect);
    }
  }

  static MaterialPage<void> _page(Place place, Widget child) =>
      MaterialPage(key: ValueKey(place), child: child);

  @override
  Widget build(BuildContext context) => Navigator(
        key: navigatorKey,
        pages: [
          _page(Place.tasks, Wrapper(router: this, tab: _tab)),
          if (_place == Place.signUp) _page(_place, const SignUpPage()),
          if (_place == Place.settings || _place._isSubpageOfSettings)
            _page(Place.settings, const Settings()),
          if (_place == Place.profile) _page(_place, const ProfilePage()),
          if (_place == Place.roles) _page(_place, const RoleTaskSettings()),
        ],
        onDidRemovePage: (page) => closed((page.key! as ValueKey<Place>).value),
      );
}

class _AddressParser extends RouteInformationParser<HistoryEntry> {
  const _AddressParser();

  @override
  Future<HistoryEntry> parseRouteInformation(RouteInformation routeInformation) {
    final parts = routeInformation.uri.pathSegments.where((p) => p.isNotEmpty);
    final from = switch (routeInformation.state) {
      {'from': final String path} => Place(path),
      _ => null,
    };
    return SynchronousFuture((place: Place('/${parts.join('/')}'), from: from));
  }

  @override
  RouteInformation restoreRouteInformation(HistoryEntry configuration) =>
      RouteInformation(
          uri: Uri(path: configuration.place.path),
          state: {'from': configuration.from?.path});
}

class _AddressBar extends PlatformRouteInformationProvider {
  _AddressBar(this._router)
      : super(
            initialRouteInformation: RouteInformation(
                uri: Uri.parse(WidgetsBinding
                    .instance.platformDispatcher.defaultRouteName)));

  final AppRouter _router;

  @override
  void routerReportsNewRouteInformation(RouteInformation routeInformation,
          {RouteInformationReportingType type =
              RouteInformationReportingType.none}) =>
      _router._updateBrowser((entry, change) =>
          super.routerReportsNewRouteInformation(
              const _AddressParser().restoreRouteInformation(entry),
              type: change));
}
