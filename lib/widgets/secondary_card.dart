import 'package:flutter/material.dart';
import 'package:animations/animations.dart';
import 'checklist.dart';
import 'navigation_bar.dart' as nav_bar;
import 'package:simple_circular_progress_bar/simple_circular_progress_bar.dart';

class SecondaryCardData {
  final List<EdgeInsets> edgeInsets;
  final List<double> widths;
  final List<String> titles;
  final List<List<String>> roles;
  final List<List<ChecklistItem>> items;

  const SecondaryCardData({required this.roles, required this.items, required this.edgeInsets, required this.widths, required this.titles});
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

    double actualHeight = nav_bar.NavBarMetrics.heightOf(context);
    List<Widget> result = [];

    for (int i = 0; i < data.titles.length; i++) {

      final items = data.items[i];
      final completedTaskAmount = items.where((item) => item.done).length;

      result.add(
        Card(
          elevation: 0,
          margin: data.edgeInsets[i],
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: OpenContainer(
              transitionType: ContainerTransitionType.fadeThrough,
              closedColor: Theme.of(context).colorScheme.secondaryContainer,
              middleColor: Theme.of(context).colorScheme.surface,
              openColor: Theme.of(context).colorScheme.surface,
              transitionDuration: const Duration(milliseconds: 350),
              closedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              closedBuilder: (context, action) {
                return SizedBox(
                  width: data.widths[i],
                  height: (actualHeight - 20) * (2/10) - 10,
                  child: InkWell(
                    child: Center(child:
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(data.titles[i]),
                          const SizedBox(
                            height: 10,
                          ),
                          SimpleCircularProgressBar(
                            // The bar only looks at its values when it is
                            // created, so new ones need a new bar.
                            key: ValueKey((completedTaskAmount, items.length)),
                            backColor: Theme.of(context).colorScheme.outline,
                            progressColors: [Theme.of(context).colorScheme.primary],
                            mergeMode: true,
                            size: 50,
                            progressStrokeWidth: 5,
                            backStrokeWidth: 5,
                            // Guard against 0/0 when a member has no tasks
                            maxValue: items.isEmpty
                                ? 1
                                : items.length.toDouble(),
                            animationDuration: 4,
                            fullProgressColor: Theme.of(context).colorScheme.error,
                            onGetText: (_) {
                              return Text("$completedTaskAmount/${items.length}");
                            },
                            valueNotifier: ValueNotifier(completedTaskAmount.toDouble()),
                          ),
                        ]
                      ),
                    )
                  ),
                );
              },
              openBuilder: (context, action) {
                return ChecklistPage(title: data.titles[i], roles: data.roles[i], items: items);
              }),
        ),);
    }
    return result;
  }
}