import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the iPhone side of lib/native/, which tests do not have. Pages
/// use it when their theme has the platform iOS.
class FakeIPhone {
  FakeIPhone() {
    _messenger
      ..setMockMethodCallHandler(SystemChannels.platform_views, _onViews)
      ..setMockMethodCallHandler(_overlays, (call) async {
        asked.add(call);
        final answer = this.answer;
        this.answer = null;
        if (answer == null) throw MissingPluginException();
        return answer(call.arguments as Map);
      });
    addTearDown(() {
      _messenger
        ..setMockMethodCallHandler(SystemChannels.platform_views, null)
        ..setMockMethodCallHandler(_overlays, null);
    });
  }

  static const _overlays = MethodChannel('toban/overlays');
  final _messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  /// The controls that exist, by the name of their channel.
  final _controls = <String, Map>{};

  /// What the controls were told to show after they had been created.
  final updates = <Map>[];

  /// The menus and alerts that were to be opened.
  final asked = <MethodCall>[];

  /// What the user does with the next one of them. Without it, this iPhone
  /// cannot open any.
  Object? Function(Map state)? answer;

  /// Taps the button of an alert that is not "Cancel".
  static Map agree(Map state) => {'button': 1, 'text': null};

  /// Taps "Cancel", or next to a menu.
  static Map cancel(Map state) => {'button': 0, 'text': null};

  Future<Object?> _onViews(MethodCall call) async {
    if (call.method == 'create') {
      final args = call.arguments as Map;
      final name = '${args['viewType']}/${args['id']}';
      _controls[name] = const StandardMessageCodec()
          .decodeMessage(ByteData.sublistView(args['params'] as Uint8List)) as Map;
      _messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        updates.add(call.arguments as Map);
        _controls[name] = call.arguments as Map;
        return null;
      });
    } else if (call.method == 'dispose') {
      _controls.removeWhere((name, _) => name.endsWith('/${call.arguments}'));
    }
    return null;
  }

  Iterable<MapEntry<String, Map>> _find(String kind, String? label) =>
      _controls.entries.where((control) =>
          control.key.startsWith('toban/$kind/') &&
          (label == null || control.value['label'] == label));

  bool has(String kind, [String? label]) => _find(kind, label).isNotEmpty;

  /// What the newest control of this [kind] shows.
  Map state(String kind, [String? label]) => _find(kind, label).last.value;

  /// The user does something with it.
  void use(String kind, {String? label, Object? event}) {
    final channel = MethodChannel(_find(kind, label).last.key);
    _messenger.handlePlatformMessage(channel.name,
        channel.codec.encodeMethodCall(MethodCall('event', event)), (_) {});
  }
}
