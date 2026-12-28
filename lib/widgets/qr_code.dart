import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

// A package for this would change the licences that are part of the app. Android
// phones could then only get it with a new release, not as a patch.

/// Shows [text] for a camera. Black on white in dark mode too, or some of them
/// would not see it.
class QrCode extends StatelessWidget {
  const QrCode(this.text, {super.key, this.size = 200});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _QrPainter(qrModules(text)));
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.modules);

  final List<List<bool>> modules;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    // With a white edge of four modules.
    final side = size.width / (modules.length + 8);
    final dark = Path();
    for (final (y, row) in modules.indexed) {
      for (final (x, isDark) in row.indexed) {
        if (isDark) {
          dark.addRect(
              Rect.fromLTWH((x + 4) * side, (y + 4) * side, side, side));
        }
      }
    }
    // As one shape, or fine lines would show between the modules.
    canvas.drawPath(dark, Paint()..color = Colors.black);
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.modules != modules;
}

// For error correction level M, by version: how many bytes of it each block has,
// and how many blocks there are.
const _correction = [
  10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, //
  26, 26, 28, 28, 28, 28,
];
const _blocks = [
  1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18,
  20, 21, //
];

/// The rows of a QR code (ISO 18004) for [text], where true is dark. Always with
/// the first of the eight masks: the others only help with monotonous texts.
@visibleForTesting
List<List<bool>> qrModules(String text) {
  final bytes = utf8.encode(text);
  int raw(int version) {
    final marks = version ~/ 7 + 2;
    return ((16 * version + 128) * version +
            64 -
            (version < 2 ? 0 : (25 * marks - 10) * marks - 55) -
            (version < 7 ? 0 : 36)) ~/
        8;
  }

  int room(int version) =>
      raw(version) - _correction[version - 1] * _blocks[version - 1];
  final version = List.generate(_blocks.length, (i) => i + 1).firstWhere(
      (v) => room(v) >= bytes.length + (v < 10 ? 2 : 3),
      orElse: () => throw ArgumentError('Too long for a QR code'));

  // The text as bytes (mode 4), its length, and something to fill up the rest.
  final bits = <int>[];
  void add(int value, int count) {
    for (var i = count - 1; i >= 0; i--) {
      bits.add(value >> i & 1);
    }
  }

  add(4, 4);
  add(bytes.length, version < 10 ? 8 : 16);
  for (final byte in bytes) {
    add(byte, 8);
  }
  add(0, 4);
  for (var filling = 0xec; bits.length < room(version) * 8; filling ^= 0xfd) {
    add(filling, 8);
  }
  final data = [
    for (var i = 0; i < bits.length; i += 8)
      bits.sublist(i, i + 8).fold(0, (byte, bit) => byte << 1 | bit)
  ];

  // Each block gets its own correction. They are then dealt out in turns, so
  // that a stain does not hit one of them alone.
  final count = _blocks[version - 1];
  final short = data.length ~/ count;
  final long = data.length % count;
  final (parts, corrections) = (<List<int>>[], <List<int>>[]);
  var at = 0;
  for (var i = 0; i < count; i++) {
    final part = data.sublist(at, at += short + (i < count - long ? 0 : 1));
    parts.add(part);
    corrections.add(_correct(part, _correction[version - 1]));
  }
  final all = [
    for (final group in [parts, corrections])
      for (var i = 0; i < group.last.length; i++)
        for (final part in group)
          if (i < part.length) part[i],
  ];

  final size = version * 4 + 17;
  final modules = List.generate(size, (_) => List<bool?>.filled(size, null));
  void set(int x, int y, bool isDark) => modules[y][x] = isDark;

  // The lines and squares by which cameras find their way.
  for (var i = 0; i < size; i++) {
    set(6, i, i.isEven);
    set(i, 6, i.isEven);
  }
  void square(int x, int y, int radius, bool Function(int distance) isDark) {
    for (var dy = -radius; dy <= radius; dy++) {
      for (var dx = -radius; dx <= radius; dx++) {
        if (min(x + dx, y + dy) < 0 || max(x + dx, y + dy) >= size) continue;
        set(x + dx, y + dy, isDark(max(dx.abs(), dy.abs())));
      }
    }
  }

  final corners = [(3, 3), (size - 4, 3), (3, size - 4)];
  for (final (x, y) in corners) {
    square(x, y, 4, (distance) => distance != 2 && distance != 4);
  }
  if (version > 1) {
    final marks = version ~/ 7 + 2;
    final step = (version * 4 + marks * 2 + 1) ~/ (marks * 2 - 2) * 2;
    final places = [
      6,
      for (var i = marks - 2; i >= 0; i--) size - 7 - i * step
    ];
    for (final x in places) {
      for (final y in places) {
        final isCorner = x == 6 && (y == 6 || y == places.last) ||
            x == places.last && y == 6;
        if (!isCorner) square(x, y, 2, (distance) => distance != 1);
      }
    }
  }

  // "Level M, first mask", twice.
  const format = 0x5412;
  for (var i = 0; i < 15; i++) {
    final isDark = format >> i & 1 == 1;
    final along = [0, 1, 2, 3, 4, 5, 7, 8];
    i < 8 ? set(8, along[i], isDark) : set(i == 8 ? 7 : 14 - i, 8, isDark);
    i < 8 ? set(size - 1 - i, 8, isDark) : set(8, size - 15 + i, isDark);
  }
  set(8, size - 8, true);
  if (version >= 7) {
    var rest = version;
    for (var i = 0; i < 12; i++) {
      rest = rest << 1 ^ (rest >> 11) * 0x1f25;
    }
    final code = version << 12 | rest;
    for (var i = 0; i < 18; i++) {
      final (a, b) = (size - 11 + i % 3, i ~/ 3);
      set(a, b, code >> i & 1 == 1);
      set(b, a, code >> i & 1 == 1);
    }
  }

  // The text goes where there is still room: from the right to the left in
  // stripes of two, up and down in turns.
  var bit = 0;
  for (var right = size - 1; right > 0; right -= 2) {
    if (right == 6) right = 5;
    final isUp = (right + 1) & 2 == 0;
    for (var i = 0; i < size; i++) {
      final y = isUp ? size - 1 - i : i;
      for (final x in [right, right - 1]) {
        if (modules[y][x] != null) continue;
        final isDark =
            bit < all.length * 8 && all[bit >> 3] >> (7 - bit % 8) & 1 == 1;
        bit++;
        set(x, y, isDark ^ (x + y).isEven);
      }
    }
  }
  return [
    for (final row in modules) [for (final module in row) module!]
  ];
}

/// [count] bytes that make up for damage to [data] (Reed-Solomon).
List<int> _correct(List<int> data, int count) {
  int times(int a, int b) {
    var product = 0;
    for (var i = 7; i >= 0; i--) {
      product = product << 1 ^ (product >> 7) * 0x11d;
      if (b >> i & 1 == 1) product ^= a;
    }
    return product;
  }

  final divisor = [...List.filled(count - 1, 0), 1];
  var root = 1;
  for (var i = 0; i < count; i++) {
    for (var j = 0; j < count; j++) {
      divisor[j] =
          times(divisor[j], root) ^ (j + 1 < count ? divisor[j + 1] : 0);
    }
    root = times(root, 2);
  }
  final rest = List.filled(count, 0, growable: true);
  for (final byte in data) {
    final factor = byte ^ rest.removeAt(0);
    rest.add(0);
    for (var i = 0; i < count; i++) {
      rest[i] ^= times(divisor[i], factor);
    }
  }
  return rest;
}
