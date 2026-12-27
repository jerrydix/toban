import 'package:chores/utils/task_state.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> role(String name, List<String> tasks) => {
      'name': name,
      'tasks': [
        for (final task in tasks) {'name': task}
      ],
    };

void main() {
  group('parseTaskTicks', () {
    test('tolerates missing and malformed data', () {
      expect(parseTaskTicks(null), isEmpty);
      expect(parseTaskTicks('nonsense'), isEmpty);
      expect(
          parseTaskTicks({
            'Kitchen': {'stove': true, 'fridge': null},
            'Broken': 3,
          }),
          {
            'Kitchen': {'stove': true, 'fridge': false},
          });
    });
  });

  group('orderTicksByConfig', () {
    final config = [
      role('Vacuum', ['stairs', 'bath']),
      role('Bathroom', ['sink']),
    ];

    test('is the same however the map arrived', () {
      final a = orderTicksByConfig(config, {
        'Bathroom': {'sink': true},
        'Vacuum': {'bath': true, 'stairs': false},
      });
      final b = orderTicksByConfig(config, {
        'Vacuum': {'stairs': false, 'bath': true},
        'Bathroom': {'sink': true},
      });
      for (final ordered in [a, b]) {
        expect(ordered.keys, ['Vacuum', 'Bathroom']);
        expect(ordered['Vacuum']!.keys, ['stairs', 'bath']);
        expect(ordered['Vacuum'], {'stairs': false, 'bath': true});
        expect(ordered['Bathroom'], {'sink': true});
      }
    });

    test('drops roles that are not configured, adds ones without ticks', () {
      expect(
          orderTicksByConfig(config, {
            'Leftover': {'x': true}
          }),
          {
            'Vacuum': {'stairs': false, 'bath': false},
            'Bathroom': {'sink': false},
          });
    });

    test('falls back to names when there is no config', () {
      final ordered = orderTicksByConfig(null, {
        'b': {'2': true, '1': false},
        'a': {},
      });
      expect(ordered.keys, ['a', 'b']);
      expect(ordered['b']!.keys, ['1', '2']);
    });
  });
}
