import 'package:serverpod_rest_generator/src/route_path.dart';
import 'package:test/test.dart';

/// Renders [segments] as `literal` / `:param` for easy comparison.
List<String> _show(List<RouteSegment> segments) => [
  for (final s in segments) s.isParam ? ':${s.value}' : s.value,
];

void main() {
  group('resourceSegments', () {
    test('maps folders and the file name to segments', () {
      expect(_show(resourceSegments('v1/projects_rest.dart')), [
        'v1',
        'projects',
      ]);
    });

    test('turns [name] folders into params', () {
      expect(
        _show(resourceSegments('v1/projects/[projectId]/tasks_rest.dart')),
        ['v1', 'projects', ':projectId', 'tasks'],
      );
    });

    test('turns snake_case into kebab-case', () {
      expect(_show(resourceSegments('admin_api/task_events_rest.dart')), [
        'admin-api',
        'task-events',
      ]);
    });
  });

  group('methodSegments', () {
    test('parses literals and params, with or without a leading slash', () {
      expect(_show(methodSegments('/:id/archive')), [':id', 'archive']);
      expect(_show(methodSegments(':id/archive')), [':id', 'archive']);
    });

    test('is empty for the resource root', () {
      expect(methodSegments('/'), isEmpty);
      expect(methodSegments(''), isEmpty);
    });
  });

  group('RelicRoute', () {
    test('names params by segment index and maps them back', () {
      final route = RelicRoute([
        ...resourceSegments('v1/projects/[projectId]/tasks_rest.dart'),
        ...methodSegments('/:id'),
      ]);
      expect(route.path, '/v1/projects/:p2/tasks/:p4');
      expect(route.routeParams, {'projectId': 'p2', 'id': 'p4'});
    });

    test('gives params at the same position the same Relic name', () {
      final get = RelicRoute([
        ...resourceSegments('v1/projects_rest.dart'),
        ...methodSegments('/:id'),
      ]);
      final tasks = RelicRoute(
        resourceSegments('v1/projects/[projectId]/tasks_rest.dart'),
      );
      expect(get.routeParams['id'], tasks.routeParams['projectId']);
    });

    test('rejects a param name used twice', () {
      expect(
        () => RelicRoute([
          ...resourceSegments('v1/projects/[id]/tasks_rest.dart'),
          ...methodSegments('/:id'),
        ]),
        throwsFormatException,
      );
    });
  });

  test('variableNameFor joins literal segments in lowerCamelCase', () {
    expect(
      variableNameFor(
        resourceSegments('v1/projects/[projectId]/task_events_rest.dart'),
      ),
      'v1ProjectsTaskEvents',
    );
  });

  test('kebabCase converts camelCase method names', () {
    expect(kebabCase('events'), 'events');
    expect(kebabCase('liveTaskEvents'), 'live-task-events');
  });
}
