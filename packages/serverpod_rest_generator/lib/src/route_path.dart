import 'package:path/path.dart' as p;

/// One segment of a route: a literal like `projects` or a parameter.
class RouteSegment {
  /// The literal text, or the Dart parameter name when [isParam].
  final String value;

  /// Whether this segment is a path parameter.
  final bool isParam;

  /// Creates a literal segment.
  const RouteSegment.literal(this.value) : isParam = false;

  /// Creates a parameter segment bound to the Dart parameter [value].
  const RouteSegment.param(this.value) : isParam = true;
}

/// The route segments a resource file's location maps to.
///
/// [relativePath] is relative to the `api` folder, e.g.
/// `v1/projects/[projectId]/tasks_rest.dart` →
/// `v1`, `projects`, param `projectId`, `tasks`. snake_case names become
/// kebab-case URL segments.
List<RouteSegment> resourceSegments(String relativePath) {
  final parts = p.split(relativePath);
  final fileName = parts.removeLast();
  const suffix = '_rest.dart';
  final resourceName = fileName.substring(0, fileName.length - suffix.length);
  return [
    for (final folder in parts)
      if (folder.startsWith('[') && folder.endsWith(']'))
        RouteSegment.param(folder.substring(1, folder.length - 1))
      else
        RouteSegment.literal(_kebab(folder)),
    RouteSegment.literal(_kebab(resourceName)),
  ];
}

/// Parses a method route like `/:id/archive` into segments.
List<RouteSegment> methodSegments(String path) => [
  for (final part in path.split('/'))
    if (part.startsWith(':'))
      RouteSegment.param(part.substring(1))
    else if (part.isNotEmpty)
      RouteSegment.literal(part),
];

/// A complete route ready for Relic, with parameters named by position.
///
/// Relic requires parameters at the same position in its route tree to share
/// a name (`/projects/:id` and `/projects/:projectId/tasks` conflict), so each
/// parameter is named `p<index>` after its segment index, and [routeParams]
/// maps every Dart parameter name to its Relic name.
class RelicRoute {
  /// The route, e.g. `/v1/projects/:p2/tasks/:p4`.
  final String path;

  /// Dart parameter name → Relic parameter name, e.g. `projectId` → `p2`.
  final Map<String, String> routeParams;

  /// Creates a route from an already built [path] and [routeParams].
  RelicRoute._(this.path, this.routeParams);

  /// Builds the Relic route for [segments].
  ///
  /// Throws a [FormatException] when two segments use the same parameter name.
  factory RelicRoute(List<RouteSegment> segments) {
    final routeParams = <String, String>{};
    final parts = <String>[];
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (!segment.isParam) {
        parts.add(segment.value);
        continue;
      }
      if (routeParams.containsKey(segment.value)) {
        throw FormatException(
          'Path parameter "${segment.value}" appears more than once.',
        );
      }
      routeParams[segment.value] = 'p$i';
      parts.add(':p$i');
    }
    return RelicRoute._('/${parts.join('/')}', routeParams);
  }
}

/// A lowerCamelCase variable name from a resource's literal segments, e.g.
/// `v1`, `projects`, `tasks` → `v1ProjectsTasks`.
String variableNameFor(List<RouteSegment> segments) {
  final words = [
    for (final segment in segments)
      if (!segment.isParam) ...segment.value.split('-'),
  ];
  return [
    words.first,
    for (final word in words.skip(1))
      word.isEmpty ? '' : word[0].toUpperCase() + word.substring(1),
  ].join();
}

/// `task_events` → `task-events`.
String _kebab(String name) => name.replaceAll('_', '-');

/// A camelCase Dart name as a URL segment: `liveEvents` → `live-events`.
String kebabCase(String camelCase) => camelCase.replaceAllMapped(
  RegExp('[A-Z]'),
  (match) => '-${match[0]!.toLowerCase()}',
);
