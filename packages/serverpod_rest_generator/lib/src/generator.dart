import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'code_writer.dart';
import 'json_schema.dart';
import 'model_index.dart';
import 'model.dart';
import 'openapi_writer.dart';
import 'resource_analyzer.dart';
import 'route_path.dart';

/// Generates the REST routes file for the Serverpod server package in
/// [serverDir].
///
/// Reads every `lib/src/api/**/*_rest.dart` file and writes
/// `lib/src/generated_rest/api_routes.dart` (or [outputPath]), formatted with
/// `dart format`, and an OpenAPI 3.1 description to [openApiPath] (default:
/// `openapi.json` next to the routes file).
/// Returns the problems found; when there are any, nothing is written.
///
/// Types the OpenAPI description cannot express are allowed any value there
/// and reported to [onWarning].
Future<List<GeneratorError>> generateRestRoutes({
  required String serverDir,
  String? outputPath,
  String? openApiPath,
  void Function(String warning)? onWarning,
}) async {
  final root = p.normalize(p.absolute(serverDir));
  final apiDir = p.join(root, 'lib', 'src', 'api');
  final output = p.normalize(
    p.absolute(
      outputPath ??
          p.join(root, 'lib', 'src', 'generated_rest', 'api_routes.dart'),
    ),
  );
  if (!Directory(apiDir).existsSync()) {
    return [GeneratorError(apiDir, null, 'Folder not found.')];
  }

  final files = _resourceFiles(apiDir);
  final ModelIndex models;
  try {
    models = await ModelIndex.load(root);
  } on Exception catch (error) {
    return [GeneratorError(root, null, 'Cannot read Serverpod models: $error')];
  }
  final schemas = JsonSchemaBuilder(models);
  final analyzer = ResourceAnalyzer(
    apiDir: apiDir,
    outputDir: p.dirname(output),
    schemas: schemas,
  );
  final resources = <RestResource>[];
  try {
    for (final (index, file) in files.indexed) {
      final resource = await analyzer.analyze(file, '_r$index');
      if (resource != null) resources.add(resource);
    }
  } finally {
    await analyzer.dispose();
  }
  if (analyzer.errors.isNotEmpty) return analyzer.errors;

  final pubspecFile = File(p.join(root, 'pubspec.yaml'));
  final pubspec = pubspecFile.existsSync()
      ? loadYaml(pubspecFile.readAsStringSync()) as Map
      : const {};
  final spec = writeOpenApi(
    resources,
    schemas,
    title: '${pubspec['name'] ?? p.basename(root)} REST API',
    version: '${pubspec['version'] ?? '0.0.0'}',
  );

  final source = writeRoutesFile(
    resources,
    analyzer.typeImports,
    jsonEncode(jsonDecode(spec)),
  );
  File(output)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(source);
  final format = await Process.run('dart', ['format', output]);
  if (format.exitCode != 0) {
    return [
      GeneratorError(output, null, 'dart format failed:\n${format.stderr}'),
    ];
  }
  File(
    openApiPath ?? p.join(p.dirname(output), 'openapi.json'),
  ).writeAsStringSync(spec);
  for (final type in schemas.unsupported) {
    onWarning?.call('OpenAPI: no schema for type $type; any value allowed.');
  }
  return const [];
}

/// The `*_rest.dart` files under [apiDir], ordered by the route they serve.
List<String> _resourceFiles(String apiDir) {
  String routeKey(String file) => resourceSegments(
    p.relative(file, from: apiDir),
  ).map((segment) => segment.value).join('/');

  return Directory(apiDir)
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => p.normalize(file.absolute.path))
      .where((file) => file.endsWith('_rest.dart'))
      .toList()
    ..sort((a, b) => routeKey(a).compareTo(routeKey(b)));
}
