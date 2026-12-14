import 'dart:io';

import 'package:serverpod_rest_generator/serverpod_rest_generator.dart';

/// Generates `lib/src/generated_rest/api_routes.dart` and `openapi.json` for
/// the server package in the current directory.
///
/// Options: `--directory <dir>` (server package, default `.`) and
/// `--output <file>` (default `lib/src/generated_rest/api_routes.dart`) and
/// `--openapi <file>` (default `openapi.json` next to the routes file).
Future<void> main(List<String> args) async {
  String? option(String name) {
    final index = args.indexOf(name);
    return index >= 0 && index + 1 < args.length ? args[index + 1] : null;
  }

  final errors = await generateRestRoutes(
    serverDir: option('--directory') ?? '.',
    outputPath: option('--output'),
    openApiPath: option('--openapi'),
    onWarning: (warning) => stderr.writeln('warning: $warning'),
  );
  if (errors.isEmpty) {
    stdout.writeln('REST routes generated.');
    return;
  }
  for (final error in errors) {
    stderr.writeln(error);
  }
  exitCode = 1;
}
