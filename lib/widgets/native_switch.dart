import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Apple's own switch, which has the look of the iOS version it runs on.
/// Only for iPhones, see ios/Runner/NativeSwitch.swift.
class NativeSwitch extends StatefulWidget {
  const NativeSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;

  /// Has to be done once the change is saved, or could not be. Until then the
  /// switch stays where the user put it, afterwards it shows [value] again.
  final Future<void> Function(bool value) onChanged;

  /// What VoiceOver reads out.
  final String label;

  @override
  State<NativeSwitch> createState() => _NativeSwitchState();
}

class _NativeSwitchState extends State<NativeSwitch> {
  static const _view = 'toban/switch';

  MethodChannel? _channel;
  Map<String, Object> _shown = const {};
  int _saving = 0;

  Map<String, Object> get _wanted {
    final theme = Theme.of(context);
    return {
      'on': widget.value,
      'label': widget.label,
      'dark': theme.brightness == Brightness.dark,
      'color': theme.colorScheme.primary.toARGB32(),
    };
  }

  void _show() {
    final wanted = _wanted;
    if (_channel == null || _saving > 0 || mapEquals(wanted, _shown)) return;
    _shown = wanted;
    _channel!.invokeMethod<void>('show', wanted);
  }

  void _created(int id) {
    _channel = MethodChannel('$_view/$id')..setMethodCallHandler(_called);
    _show();
  }

  Future<void> _called(MethodCall call) async {
    if (call.method != 'changed' || !mounted) return;
    final on = call.arguments as bool;
    _shown = {..._shown, 'on': on};
    _saving++;
    try {
      await widget.onChanged(on);
    } finally {
      // If the page took over the change, that gets here with the next frame.
      await WidgetsBinding.instance.endOfFrame;
      _saving--;
      if (mounted) _show();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void didUpdateWidget(NativeSwitch oldWidget) {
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
    if (_channel == null) _shown = _wanted;
    return SizedBox(
      // Room for the widest one so far. It sits at the right end.
      width: 70,
      height: 36,
      child: UiKitView(
        viewType: _view,
        creationParams: _shown,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _created,
        // Reacts to the finger right away, the glass effect needs that.
        gestureRecognizers: const {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
      ),
    );
  }
}
