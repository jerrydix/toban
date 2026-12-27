import 'package:chores/utils/task_state.dart';
import 'package:chores/views/role_task_settings.dart';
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

  group('carryOverTicks', () {
    test('keeps ticks through renames of the role and the chore', () {
      final list = TaskList(title: 'Kitchen', items: [
        TaskItem('stove', null),
        TaskItem('fridge', null),
      ]);
      list.title = 'Cooking area';
      list.items.first.label = 'hob';
      list.items.add(TaskItem('new chore', null));

      expect(
          carryOverTicks([
            list
          ], {
            'Kitchen': {'stove': true, 'fridge': false, 'deleted': true}
          }),
          {
            'Cooking area': {'hob': true, 'fridge': false, 'new chore': false},
          });
    });

    test('swapping two names swaps their ticks', () {
      final a = TaskList(title: 'A', items: [TaskItem('x', null)]);
      final b = TaskList(title: 'B', items: [TaskItem('x', null)]);
      a.title = 'B';
      b.title = 'A';
      expect(
          carryOverTicks([
            a,
            b
          ], {
            'A': {'x': true},
            'B': {'x': false}
          }),
          {
            'B': {'x': true},
            'A': {'x': false},
          });
    });
  });
}
