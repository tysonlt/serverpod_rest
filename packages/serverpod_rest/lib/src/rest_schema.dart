import 'dart:convert';

/// A generated OpenAPI description, used to check request bodies against the
/// schemas it gives them.
class RestSpec {
  final Map<String, dynamic> _spec;

  /// Parses the OpenAPI JSON [openApiJson].
  RestSpec(String openApiJson)
    : _spec = jsonDecode(openApiJson) as Map<String, dynamic>;

  /// The request body schema of the operation [operationId].
  ///
  /// Throws when the description has no such operation or it takes no body,
  /// which means the generated routes and description are out of step.
  RestSchema requestBody(String operationId) {
    final paths = _spec['paths'] as Map<String, dynamic>;
    for (final operations in paths.values) {
      for (final operation in (operations as Map<String, dynamic>).values) {
        if (operation['operationId'] != operationId) continue;
        final schema =
            operation['requestBody']['content']['application/json']['schema'];
        return RestSchema._(
          schema as Map<String, dynamic>,
          (_spec['components']?['schemas'] ?? const {}) as Map<String, dynamic>,
        );
      }
    }
    throw ArgumentError.value(operationId, 'operationId', 'Not in the spec.');
  }
}

/// One way a JSON value does not match its schema.
class RestFieldError {
  /// Where in the value, as a JSON Pointer in URI fragment form (`#/a/0`).
  final String pointer;

  /// What is wrong there, e.g. `Must be a string.`
  final String detail;

  /// Creates an error at [pointer].
  const RestFieldError(this.pointer, this.detail);

  /// The error as an RFC 9457 `errors` entry.
  Map<String, String> toJson() => {'pointer': pointer, 'detail': detail};

  @override
  String toString() => '$pointer: $detail';
}

/// A JSON Schema from a [RestSpec], checked in the subset the generator
/// writes: `type` (one or a list, `null` included), `pattern`, `enum`,
/// `properties`, `required`, `items`, `additionalProperties`, `anyOf` and
/// `$ref`. `format` words the errors, and for `date-time` the date must
/// also be a real calendar date.
///
/// Properties the schema does not list are allowed.
class RestSchema {
  final Map<String, dynamic> _schema;
  final Map<String, dynamic> _components;

  RestSchema._(this._schema, this._components);

  /// Every way [value] does not match this schema; empty when it matches.
  List<RestFieldError> check(Object? value) => _errorsOf(value, _schema, '#');

  /// Adds to [errors] each way [value], at [pointer], does not match [schema].
  void _check(
    Object? value,
    Map<String, dynamic> schema,
    String pointer,
    List<RestFieldError> errors,
  ) {
    final ref = schema[r'$ref'];
    if (ref is String) {
      final name = ref.substring(ref.lastIndexOf('/') + 1);
      schema = _components[name] as Map<String, dynamic>;
    }
    final anyOf = schema['anyOf'];
    if (anyOf is List) {
      final failures = [
        for (final branch in anyOf)
          _errorsOf(value, branch as Map<String, dynamic>, pointer),
      ];
      // None matched: report the first branch, the one a nullable value's
      // `anyOf: [schema, {type: null}]` is really about.
      if (!failures.any((f) => f.isEmpty)) errors.addAll(failures.first);
      return;
    }

    final type = schema['type'];
    final types = type is List ? type.cast<String>() : [?type as String?];
    if (value == null) {
      if (schema.isNotEmpty && !types.contains('null')) {
        errors.add(RestFieldError(pointer, 'Must not be null.'));
      }
      return;
    }
    if (types.isNotEmpty && !types.any((t) => _hasType(value, t))) {
      final expected = types.where((t) => t != 'null').map(_article);
      errors.add(RestFieldError(pointer, 'Must be ${expected.join(' or ')}.'));
      return;
    }
    final allowed = schema['enum'];
    if (allowed is List && !allowed.contains(value)) {
      errors.add(
        RestFieldError(pointer, 'Must be one of: ${allowed.join(', ')}.'),
      );
      return;
    }
    final pattern = schema['pattern'];
    if (value is String &&
        ((pattern is String && !_matches(pattern, value)) ||
            (schema['format'] == 'date-time' && !_isCalendarDate(value)))) {
      errors.add(RestFieldError(pointer, _patternDetail(schema)));
    }

    if (value is Map<String, dynamic>) {
      final properties = (schema['properties'] ?? const {}) as Map;
      for (final name in (schema['required'] ?? const []) as List) {
        if (!value.containsKey(name)) {
          errors.add(RestFieldError('$pointer/${_escape(name)}', 'Required.'));
        }
      }
      final additional = schema['additionalProperties'];
      for (final MapEntry(:key, value: item) in value.entries) {
        final property = properties[key] ?? additional;
        if (property is Map<String, dynamic>) {
          _check(item, property, '$pointer/${_escape(key)}', errors);
        }
      }
    }
    final items = schema['items'];
    if (value is List && items is Map<String, dynamic>) {
      for (final (index, item) in value.indexed) {
        _check(item, items, '$pointer/$index', errors);
      }
    }
  }

  /// The errors of [value], at [pointer], against [schema] alone.
  List<RestFieldError> _errorsOf(
    Object? value,
    Map<String, dynamic> schema,
    String pointer,
  ) {
    final errors = <RestFieldError>[];
    _check(value, schema, pointer, errors);
    return errors;
  }

  /// Whether [value] is of the JSON Schema [type].
  static bool _hasType(Object value, String type) => switch (type) {
    'string' => value is String,
    'integer' => value is int,
    'number' => value is num,
    'boolean' => value is bool,
    'object' => value is Map,
    'array' => value is List,
    'null' => false, // Callers handle null before asking.
    _ => true,
  };

  /// Patterns compiled so far, by source.
  static final _patterns = <String, RegExp>{};

  /// Whether [value] matches the JSON Schema [pattern].
  static bool _matches(String pattern, String value) =>
      _patterns.putIfAbsent(pattern, () => RegExp(pattern)).hasMatch(value);

  /// Whether the `yyyy-mm-dd` that [dateTime] starts with is a real date,
  /// e.g. not June 31, which a `pattern` cannot tell and Dart rolls over.
  static bool _isCalendarDate(String dateTime) {
    final parts = dateTime.split('T').first.split('-').map(int.tryParse);
    if (parts.toList() case [final year?, final month?, final day?]) {
      final date = DateTime.utc(year, month, day);
      return date.year == year && date.month == month && date.day == day;
    }
    return false;
  }

  /// What a string failing [schema]'s `pattern` must be, from its `format`.
  static String _patternDetail(Map<String, dynamic> schema) =>
      switch (schema['format']) {
        'date-time' => 'Must be a date-time.',
        'uuid' => 'Must be a UUID.',
        _ => 'Must match ${schema['pattern']}.',
      };

  /// [type] with its indefinite article, e.g. `an integer`.
  static String _article(String type) =>
      '${'aeiou'.contains(type[0]) ? 'an' : 'a'} $type';

  /// [key] escaped as a JSON Pointer token.
  static String _escape(String key) =>
      key.replaceAll('~', '~0').replaceAll('/', '~1');
}
