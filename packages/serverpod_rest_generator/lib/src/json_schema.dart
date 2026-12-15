import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:serverpod_cli/analyzer.dart';

import 'model_index.dart';

/// An RFC 3339 date-time with an upper-case `T`, as Dart parses it. JSON
/// Schema treats `format` as a hint, so the schema also carries this as a
/// `pattern`, which checkers enforce. Month, day, time and offset ranges are
/// checked, because Dart rolls `2026-00-00` over to a real date.
const _dateTime =
    r'^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d+)?([Zz]|[+-]([01]\d|2[0-3]):[0-5]\d)$';

/// A UUID in its text form, enforced as a `pattern` like [_dateTime].
const _uuid =
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';

/// A JSON Schema (OpenAPI 3.1 dialect) as a JSON-ready map.
typedef JsonSchema = Map<String, Object?>;

/// Builds JSON Schemas for Dart types as Serverpod's protocol encodes them,
/// collecting each model and enum once as a named component.
class JsonSchemaBuilder {
  /// The server package's models, for field scopes, defaults, JSON keys,
  /// inherited fields and enum serialization.
  final ModelIndex models;

  /// Named schemas, referenced as `#/components/schemas/<name>`.
  final components = <String, JsonSchema>{};

  /// Types that could not be described; their schema is `{}` (any value).
  final unsupported = <String>{};

  /// Creates a builder for a package with [models].
  JsonSchemaBuilder(this.models);

  /// The schema of a JSON value of [type], allowing `null` when [type] is
  /// nullable. Used for properties, list items, map values and body fields.
  JsonSchema valueSchemaFor(DartType type) {
    final schema = schemaFor(type);
    if (!isNullable(type) || schema.isEmpty) return schema;
    final jsonType = schema['type'];
    if (jsonType is String)
      return {
        ...schema,
        'type': [jsonType, 'null'],
      };
    return {
      'anyOf': [
        schema,
        {'type': 'null'},
      ],
    };
  }

  /// The schema of [type]'s JSON form, never `null`. Where a `null` may be
  /// sent instead, use [valueSchemaFor]; parameters and results express
  /// nullability by being optional.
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
      return {
        'type': 'array',
        'items': valueSchemaFor(type.typeArguments.single),
      };
    }
    if (type.isDartCoreMap) {
      final [key, value] = type.typeArguments;
      if (key.isDartCoreString) {
        return {
          'type': 'object',
          'additionalProperties': valueSchemaFor(value),
        };
      }
      return {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {'k': schemaFor(key), 'v': valueSchemaFor(value)},
          'required': ['k', 'v'],
        },
      };
    }
    final coreType = element.library.isDartCore ? name : null;
    switch (coreType ?? '${element.library.uri.pathSegments.first}:$name') {
      case 'DateTime':
        return {'type': 'string', 'format': 'date-time', 'pattern': _dateTime};
      case 'Duration':
        return {'type': 'integer', 'description': 'Milliseconds.'};
      case 'BigInt':
        return {'type': 'string', 'description': 'Integer as a string.'};
      case 'Uri':
        return {'type': 'string', 'format': 'uri'};
      case 'uuid:UuidValue':
        return {'type': 'string', 'format': 'uuid', 'pattern': _uuid};
    }
    if (element is EnumElement) return _enum(element);
    if (element is ClassElement && models[name] is ClassDefinition) {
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
    final model = models[element.name!];
    final byIndex =
        model is EnumDefinition && model.serialized.name == 'byIndex';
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

  /// A Serverpod model class: its fields, inherited ones included, minus
  /// those not sent to clients (`scope=serverOnly` or `scope=none`), each
  /// under its JSON key.
  ///
  /// A field is required when it is not nullable and has no default, which
  /// holds for both requests and responses.
  JsonSchema _model(ClassElement element) => _ref(element.name!, () {
    final definition = models[element.name!]! as ClassDefinition;
    final properties = <String, JsonSchema>{};
    final required = <String>[];
    for (final field in definition.fieldsIncludingInherited) {
      if (field.scope != ModelFieldScopeDefinition.all) continue;
      final getter = _getter(element, field.name);
      if (getter == null) continue;
      properties[field.jsonKey] = {
        ...valueSchemaFor(getter.returnType),
        'description': ?docs(getter.variable),
      };
      if (!isNullable(getter.returnType) && !field.hasDefaults) {
        required.add(field.jsonKey);
      }
    }
    return {
      'type': 'object',
      'description': ?docs(element),
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
    };
  });

  /// The getter [name] of [element] or of a class it extends.
  static GetterElement? _getter(ClassElement element, String name) {
    for (final type in [element.thisType, ...element.allSupertypes]) {
      final getter = type.getGetter(name);
      if (getter != null) return getter;
    }
    return null;
  }

  /// Records [type] as not describable and allows any value.
  JsonSchema _unsupported(DartType type) {
    unsupported.add(type.getDisplayString());
    return {};
  }
}
