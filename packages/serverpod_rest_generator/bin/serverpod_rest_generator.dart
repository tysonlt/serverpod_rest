import 'dart:io';

import 'package:serverpod_rest_generator/serverpod_rest_generator.dart';

/// Generates `lib/src/generated_rest/api_routes.dart` for the server package
/// in the current directory.
///
/// Options: `--directory <dir>` (server package, default `.`) and
/// `--output <file>` (default `lib/src/generated_rest/api_routes.dart`).
Future<void> main(List<String> args) async {
  String? option(String name) {
    final index = args.indexOf(name);
    return index >= 0 && index + 1 < args.length ? args[index + 1] : null;
  }

  final errors = await generateRestRoutes(
    serverDir: option('--directory') ?? '.',
    outputPath: option('--output'),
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
