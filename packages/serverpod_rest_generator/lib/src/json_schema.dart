import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';

import 'model_index.dart';

/// A JSON Schema (OpenAPI 3.1 dialect) as a JSON-ready map.
typedef JsonSchema = Map<String, Object?>;

/// Builds JSON Schemas for Dart types as Serverpod's protocol encodes them,
/// collecting each model and enum once as a named component.
class JsonSchemaBuilder {
  /// The server package's models, for server-only fields, defaults and enum
  /// serialization.
  final ModelIndex models;

  /// Named schemas, referenced as `#/components/schemas/<name>`.
  final components = <String, JsonSchema>{};

  /// Types that could not be described; their schema is `{}` (any value).
  final unsupported = <String>{};

  /// Creates a builder for a package with [models].
  JsonSchemaBuilder(this.models);

  /// The schema of [type]'s JSON form. Nullability is not part of the schema:
  /// callers express it as an optional property or parameter.
  JsonSchema schemaFor(DartType type) {
    if (type is! InterfaceType) return _unsupported(type);
    final element = type.element;
    final name = element.name!;
    if (type.isDartCoreString) return {'type': 'string'};
    if (type.isDartCoreInt) return {'type': 'integer', 'format': 'int64'};
    if (type.isDartCoreDouble) return {'type': 'number', 'format': 'double'};
    if (type.isDartCoreBool) return {'type': 'boolean'};
    if (type.isDartCoreObject) return {};
    if (type.isDartCoreList || type.isDartCoreSet) {
      return {'type': 'array', 'items': schemaFor(type.typeArguments.single)};
    }
    if (type.isDartCoreMap) {
      final [key, value] = type.typeArguments;
      if (key.isDartCoreString) {
        return {'type': 'object', 'additionalProperties': schemaFor(value)};
      }
      return {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {'k': schemaFor(key), 'v': schemaFor(value)},
          'required': ['k', 'v'],
        },
      };
    }
    final coreType = element.library.isDartCore ? name : null;
    switch (coreType ?? '${element.library.uri.pathSegments.first}:$name') {
      case 'DateTime':
        return {'type': 'string', 'format': 'date-time'};
      case 'Duration':
        return {'type': 'integer', 'description': 'Milliseconds.'};
      case 'BigInt':
        return {'type': 'string', 'description': 'Integer as a string.'};
      case 'Uri':
        return {'type': 'string', 'format': 'uri'};
      case 'uuid:UuidValue':
        return {'type': 'string', 'format': 'uuid'};
    }
    if (element is EnumElement) return _enum(element);
    if (element is ClassElement && models[name] != null) {
      return _model(element);
    }
    return _unsupported(type);
  }

  /// Whether [type] ends in `?`.
  static bool isNullable(DartType type) =>
      type.nullabilitySuffix == NullabilitySuffix.question;

  /// The `///` documentation of [element] as plain text, if any.
  static String? docs(Element element) {
    final comment = element.documentationComment;
    if (comment == null) return null;
    return comment
        .split('\n')
        .map((line) => line.trim().replaceFirst(RegExp(r'^/// ?'), ''))
        .join('\n')
        .trim();
  }

  /// A reference to the component [name], building it with [build] once.
  JsonSchema _ref(String name, JsonSchema Function() build) {
    if (!components.containsKey(name)) {
      components[name] = {}; // Placeholder, so recursive models terminate.
      components[name] = build();
    }
    return {r'$ref': '#/components/schemas/$name'};
  }

  /// An enum, by name or by index as its model says.
  JsonSchema _enum(EnumElement element) => _ref(element.name!, () {
    final values = [for (final c in element.constants) c.name!];
    final byIndex = models[element.name!]?.byIndex ?? false;
    return {
      'description': ?docs(element),
      if (byIndex) ...{
        'type': 'integer',
        'enum': [for (var i = 0; i < values.length; i++) i],
        'x-enum-names': values,
      } else ...{
        'type': 'string',
        'enum': values,
      },
    };
  });

  /// A Serverpod model class: its instance fields, minus server-only ones.
  ///
  /// A field is required when it is not nullable and has no default, which
  /// holds for both requests and responses.
  JsonSchema _model(ClassElement element) => _ref(element.name!, () {
    final definition = models[element.name!]!;
    final properties = <String, JsonSchema>{};
    final required = <String>[];
    for (final field in element.fields) {
      final name = field.name!;
      if (field.isStatic || !field.isOriginDeclaration) continue;
      final model = definition.fields[name];
      if (model?.serverOnly ?? false) continue;
      final schema = schemaFor(field.type);
      properties[name] = {...schema, 'description': ?docs(field)};
      if (!isNullable(field.type) && !(model?.hasDefault ?? false)) {
        required.add(name);
      }
    }
    return {
      'type': 'object',
      'description': ?docs(element),
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
    };
  });

  /// Records [type] as not describable and allows any value.
  JsonSchema _unsupported(DartType type) {
    unsupported.add(type.getDisplayString());
    return {};
  }
}
