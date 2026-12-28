import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Whether to use Apple's own controls, which look like the iOS version they
/// run on, Liquid Glass included. Flutter's do not.
bool hasNativeControls(BuildContext context) =>
    !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS;

/// What a control or overlay needs to know to fit in with the app.
Map<String, Object> nativeColors(BuildContext context,
    {bool prominent = false}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  return {
    'dark': theme.brightness == Brightness.dark,
    'tint': (prominent ? colors.primaryContainer : colors.primary).toARGB32(),
    'onTint': colors.onPrimaryContainer.toARGB32(),
  };
}

/// One of the controls in ios/Runner/NativeControls.swift. Has to be given a
/// size, as it takes all the room there is.
class NativeView extends StatefulWidget {
  const NativeView({
    super.key,
    required this.id,
    required this.state,
    required this.onEvent,
    this.changesItself = true,
  });

  /// Its name in ios/Runner/NativeBridge.swift.
  final String id;

  /// What it shows.
  final Map<String, Object?> state;

  /// The user did something with the control, which already shows that. When
  /// this is done, it goes back to showing [state].
  final FutureOr<void> Function(Object? event) onEvent;

  /// Whether using it changes what it shows, as with a switch.
  final bool changesItself;

  @override
  State<NativeView> createState() => _NativeViewState();
}

class _NativeViewState extends State<NativeView> {
  /// Around the control, for the shadow of the glass and because it grows when
  /// touched. The same as in NativeBridge.swift.
  static const _room = 16.0;

  MethodChannel? _channel;
  int _busy = 0;

  /// What the control was last told to show. Null once the user changed it.
  String? _shown;

  void _show() {
    if (_channel == null || _busy > 0) return;
    final wanted = jsonEncode(widget.state);
    if (wanted == _shown) return;
    _shown = wanted;
    _channel!.invokeMethod<void>('show', widget.state);
  }

  void _created(int id) {
    _channel = MethodChannel('${widget.id}/$id')..setMethodCallHandler(_called);
    _show();
  }

  Future<void> _called(MethodCall call) async {
    if (call.method != 'event' || !mounted) return;
    if (widget.changesItself) _shown = null;
    _busy++;
    try {
      await widget.onEvent(call.arguments);
    } finally {
      // If the page took over the change, that gets here with the next frame.
      await WidgetsBinding.instance.endOfFrame;
      _busy--;
      if (mounted) _show();
    }
  }

  @override
  void didUpdateWidget(NativeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _show();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The view is created with the state of the first build. Later ones have to
    // be sent, also those from before it is there.
    _shown ??= _channel == null ? jsonEncode(widget.state) : null;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: -_room,
          top: -_room,
          right: -_room,
          bottom: -_room,
          child: UiKitView(
            viewType: widget.id,
            creationParams: widget.state,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _created,
            // Reacts to the finger right away, the glass effect needs that.
            gestureRecognizers: const {
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
            },
          ),
        ),
      ],
    );
  }
}
