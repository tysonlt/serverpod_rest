import 'dart:io';

import 'package:yaml/yaml.dart';

/// What a `.spy.yaml` model says about one field, beyond its Dart type.
class ModelField {
  /// Whether the field is `scope=serverOnly`, so never sent to clients.
  final bool serverOnly;

  /// Whether the field has a `default=` / `defaultModel=` value, so a client
  /// may leave it out.
  final bool hasDefault;

  /// Creates a field description.
  const ModelField({required this.serverOnly, required this.hasDefault});
}

/// One `class:`, `exception:` or `enum:` from a `.spy.yaml` file.
class ModelDefinition {
  /// Whether this is an enum.
  final bool isEnum;

  /// For an enum: whether it is `serialized: byIndex` (else by name).
  final bool byIndex;

  /// For a class or exception: its fields by name.
  final Map<String, ModelField> fields;

  /// Creates a model definition.
  const ModelDefinition({
    required this.isEnum,
    required this.byIndex,
    required this.fields,
  });
}

/// The Serverpod models (`lib/**/*.spy.yaml`) of a server package, by name.
///
/// The Dart classes generated from them carry the field types; this index
/// adds what the types do not: server-only fields, defaults, and how enums
/// are serialized.
class ModelIndex {
  /// Definitions by class or enum name.
  final Map<String, ModelDefinition> models;

  /// Creates an index from [models].
  const ModelIndex(this.models);

  /// Reads every `.spy.yaml` file under [libDir].
  factory ModelIndex.read(String libDir) {
    final models = <String, ModelDefinition>{};
    final files = Directory(libDir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.spy.yaml'));
    for (final file in files) {
      final yaml = loadYaml(file.readAsStringSync());
      if (yaml is! YamlMap) continue;
      final name = yaml['class'] ?? yaml['exception'] ?? yaml['enum'];
      if (name is! String) continue;
      models[name] = ModelDefinition(
        isEnum: yaml.containsKey('enum'),
        byIndex: yaml['serialized'] == 'byIndex',
        fields: {
          for (final MapEntry(:key, :value)
              in ((yaml['fields'] as YamlMap?) ?? YamlMap()).entries)
            '$key': _field('$value'),
        },
      );
    }
    return ModelIndex(models);
  }

  /// The definition named [name], if the package declares one.
  ModelDefinition? operator [](String name) => models[name];
}

/// Parses a field's `Type, option, option` text; only the options matter.
ModelField _field(String text) {
  final options = _splitTopLevel(text).skip(1).map((o) => o.trim());
  return ModelField(
    serverOnly: options.contains('scope=serverOnly'),
    hasDefault: options.any(
      (o) => o.startsWith('default=') || o.startsWith('defaultModel='),
    ),
  );
}

/// Splits [text] at commas that are not inside `<>` or `()`, so
/// `Map<String, int>, default=…` keeps the type whole.
List<String> _splitTopLevel(String text) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (char == '<' || char == '(') depth++;
    if (char == '>' || char == ')') depth--;
    if (char == ',' && depth == 0) {
      parts.add(text.substring(start, i));
      start = i + 1;
    }
  }
  return parts..add(text.substring(start));
}
