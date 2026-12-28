import 'package:flutter/material.dart';
import 'package:animations/animations.dart';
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
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: cards),
    );
  }

  List<Widget> createSecondaryCards(SecondaryCardData data) {

    final height =
        (nav_bar.NavBarMetrics.heightOf(context) - 20) * (2 / 10) - 10;

    return [
      for (int i = 0; i < data.titles.length; i++)
        _MemberCard(
          key: ValueKey(data.ids[i]),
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
  final String name;
  final List<String> roles;
  final List<ChecklistItem> items;
  final bool householdHasChores;
  final EdgeInsets margin;
  final double width;
  final double height;

  const _MemberCard({
    super.key,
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
    _shown.dispose();
    super.dispose();
  }

  Future<void> _open(VoidCallback openContainer) async {
    // A second tap during the head start would open the page twice.
    if (_opening) return;
    _opening = true;
    await Future<void>.delayed(_inkHeadStart);
    _opening = false;
    if (mounted) openContainer();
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
        closedBuilder: (context, openContainer) => SizedBox(
          width: widget.width,
          height: widget.height,
          child: InkWell(
            onTap: () => _open(openContainer),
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
        ),
        openBuilder: (context, _) => ValueListenableBuilder(
          valueListenable: _shown,
          builder: (context, shown, _) => ChecklistPage(
            title: shown.name,
            roles: shown.roles,
            items: shown.items,
            householdHasChores: shown.householdHasChores,
          ),
        ),
      ),
    );
  }
}
