import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'native_view.dart';

const _channel = MethodChannel('toban/overlays');

/// Apple's menu next to the widget of [context].
///
/// Returns false if this iOS version is too old for that, otherwise calls
/// [onChosen] unless the user closes the menu.
Future<bool> showNativeMenu(
  BuildContext context, {
  required List<({String title, String? hint})> options,
  required int? chosen,
  required void Function(int index) onChosen,
}) async {
  final box = context.findRenderObject()! as RenderBox;
  final place = box.localToGlobal(Offset.zero) & box.size;
  final int? index;
  try {
    index = await _channel.invokeMethod<int>('menu', {
      ...nativeColors(context),
      'place': [place.left, place.top, place.width, place.height],
      'options': [
        for (final option in options)
          {'title': option.title, 'hint': option.hint},
      ],
      'chosen': chosen,
    });
  } on MissingPluginException {
    return false;
  }
  if (index != null) onChosen(index);
  return true;
}

/// Apple's alert with a way out and one thing to do.
///
/// Returns null if the user cancels, otherwise what is in the text field, which
/// is there if it has a [hint].
Future<String?> showNativeAlert(
  BuildContext context, {
  required String title,
  String? message,
  required String cancel,
  required String action,
  bool destructive = false,
  String? hint,
}) async {
  final answer = await _channel.invokeMapMethod<String, Object?>('alert', {
    ...nativeColors(context),
    'title': title,
    'message': message,
    'buttons': [
      {'title': cancel, 'style': 'cancel'},
      {'title': action, 'style': destructive ? 'destructive' : 'default'},
    ],
    if (hint != null) 'field': {'hint': hint, 'email': true},
  });
  if (answer?['button'] != 1) return null;
  return answer?['text'] as String? ?? '';
}
