import 'package:flutter/material.dart';

/// How many of [max] there are, in numbers and as a ring around them.
class Ring extends StatelessWidget {
  final int value;
  final int max;
  final double size;
  final double strokeWidth;
  final Color color;

  /// Once all of them are there.
  final Color fullColor;
  final Color backColor;

  const Ring({
    super.key,
    required this.value,
    required this.max,
    required this.size,
    required this.strokeWidth,
    required this.color,
    required this.fullColor,
    required this.backColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text('$value/$max'),
          Positioned.fill(
            // Moves on from where it is when the value changes.
            child: TweenAnimationBuilder(
              tween: Tween<double>(begin: 0, end: max == 0 ? 0 : value / max),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOutCubic,
              builder: (context, part, _) => CircularProgressIndicator(
                value: part,
                strokeWidth: strokeWidth,
                // Round ends would leave a dot when there is nothing yet.
                strokeCap: part == 0 ? StrokeCap.butt : StrokeCap.round,
                color: part == 1 ? fullColor : color,
                backgroundColor: backColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
