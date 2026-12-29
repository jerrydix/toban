import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:animations/animations.dart';
import '../app_router.dart';
import 'checklist.dart';
import 'navigation_bar.dart' as nav_bar;
import 'ring.dart';

class SecondaryCardData {
  final List<EdgeInsets> edgeInsets;
  final List<double> widths;
  final List<String> titles;

  /// Tell the housemates apart: names are not unique.
  final List<String> ids;
  final List<List<String>> roles;
  final List<List<ChecklistItem>> items;
  final bool householdHasChores;

  const SecondaryCardData({required this.roles, required this.items, required this.householdHasChores, required this.edgeInsets, required this.widths, required this.titles, required this.ids});
}

class SecondaryCard extends StatefulWidget {

  final SecondaryCardData data;

  const SecondaryCard({super.key, required this.data});

  @override
  State<SecondaryCard> createState() => _SecondaryCardState();
}

class _SecondaryCardState extends State<SecondaryCard> {

  @override
  Widget build(BuildContext context) {
    final cards = createSecondaryCards(widget.data);
    if (widget.data.titles.length <= 3) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: cards,
      );
    }
    return ScrollConfiguration(
      // A mouse could otherwise not get to the last ones: its wheel only
      // scrolls up and down.
      behavior: ScrollConfiguration.of(context)
          .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: cards),
      ),
    );
  }

  List<Widget> createSecondaryCards(SecondaryCardData data) {

    final height =
        (nav_bar.NavBarMetrics.heightOf(context) - 20) * (2 / 10) - 10;

    return [
      for (int i = 0; i < data.titles.length; i++)
        _MemberCard(
          key: ValueKey(data.ids[i]),
          place: Place.flatmate(data.ids[i]),
          name: data.titles[i],
          roles: data.roles[i],
          items: data.items[i],
          householdHasChores: data.householdHasChores,
          margin: data.edgeInsets[i],
          width: data.widths[i],
          height: height,
        ),
    ];
  }
}

/// One housemate's progress; opens the list of their chores.
class _MemberCard extends StatefulWidget {
  /// The opened page.
  final Place place;
  final String name;
  final List<String> roles;
  final List<ChecklistItem> items;
  final bool householdHasChores;
  final EdgeInsets margin;
  final double width;
  final double height;

  const _MemberCard({
    super.key,
    required this.place,
    required this.name,
    required this.roles,
    required this.items,
    required this.householdHasChores,
    required this.margin,
    required this.width,
    required this.height,
  });

  @override
  State<_MemberCard> createState() => _MemberCardState();
}

class _MemberCardState extends State<_MemberCard> {
  /// Opening the page replaces the card at once, and the ink with it. A quick
  /// tap would never show any without this head start.
  static const _inkHeadStart = Duration(milliseconds: 150);

  bool _opening = false;

  /// What the opened page shows. That one is not below this card, so it does
  /// not change along with it.
  late final _shown = ValueNotifier(widget);

  /// Null in a test of the card alone. It then opens and closes by itself.
  AppRouter? _router;
  late VoidCallback _openContainer;
  bool _isOpen = false;

  /// The opened page, from when it has been built.
  ModalRoute<Object?>? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = AppRouter.maybeOf(context);
    if (router == _router) return;
    _router?.removeListener(_followSoon);
    _router = router?..addListener(_followSoon);
    if (router != null) _followSoon();
  }

  /// Once the pages above and below are the ones that belong to the new place.
  void _followSoon() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());

  /// Opens or closes the page, as the router says. It may have come there with
  /// the browser's back or forward button, and not through this card.
  void _follow() {
    if (!mounted) return;
    final isWanted = _router!.place == widget.place;
    final page = _page;
    if (isWanted && !_isOpen) {
      _isOpen = true;
      _openContainer();
    } else if (!isWanted && _isOpen && page != null && page.isActive) {
      final navigator = page.navigator!;
      page.isCurrent ? navigator.pop() : navigator.removeRoute(page);
    }
  }

  void _onClosed() {
    _isOpen = false;
    _page = null;
    _router?.closed(widget.place);
  }

  @override
  void didUpdateWidget(_MemberCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The page cannot be marked for a rebuild in the middle of one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _shown.value = widget;
    });
  }

  @override
  void dispose() {
    _router?.removeListener(_followSoon);
    _shown.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    // A second tap during the head start would open the page twice.
    if (_opening) return;
    _opening = true;
    await Future<void>.delayed(_inkHeadStart);
    _opening = false;
    if (!mounted) return;
    final router = _router;
    router == null ? _openContainer() : router.open(widget.place);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = widget.items;
    final done = items.where((item) => item.done).length;

    return Card(
      elevation: 0,
      margin: widget.margin,
      color: colors.secondaryContainer,
      child: OpenContainer(
        transitionType: ContainerTransitionType.fadeThrough,
        closedColor: colors.secondaryContainer,
        middleColor: colors.surface,
        openColor: colors.surface,
        transitionDuration: const Duration(milliseconds: 350),
        // The radius of the Card around it, so that the ink reaches its edges.
        closedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        // The InkWell below takes the tap instead: OpenContainer reacts to it
        // without any ink.
        tappable: false,
        // Tells the router that this is no dialog.
        routeSettings: RouteSettings(name: widget.place.path),
        onClosed: (_) => _onClosed(),
        closedBuilder: (context, openContainer) {
          _openContainer = openContainer;
          return SizedBox(
            width: widget.width,
            height: widget.height,
            child: InkWell(
              onTap: _open,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(widget.name),
                  const SizedBox(height: 10),
                  Ring(
                    value: done,
                    max: items.length,
                    size: 50,
                    strokeWidth: 5,
                    color: colors.primary,
                    fullColor: colors.tertiary,
                    backColor: colors.outline,
                  ),
                ],
              ),
            ),
          );
        },
        openBuilder: (context, _) {
          _page = ModalRoute.of(context);
          return ValueListenableBuilder(
            valueListenable: _shown,
            builder: (context, shown, _) => ChecklistPage(
              title: shown.name,
              roles: shown.roles,
              items: shown.items,
              householdHasChores: shown.householdHasChores,
            ),
          );
        },
      ),
    );
  }
}
