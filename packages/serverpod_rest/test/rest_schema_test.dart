import 'dart:convert';

import 'package:serverpod_rest/serverpod_rest.dart';
import 'package:test/test.dart';

/// A spec with one operation, `create`, whose body is [body], and the
/// component schemas [components].
RestSchema _schema(
  Map<String, Object?> body, [
  Map<String, Object?> components = const {},
]) => RestSpec(
  jsonEncode({
    'paths': {
      '/x': {
        'post': {
          'operationId': 'create',
          'requestBody': {
            'content': {
              'application/json': {'schema': body},
            },
          },
        },
      },
    },
    'components': {'schemas': components},
  }),
).requestBody('create');

/// [schema]'s errors for [value], as `pointer: detail` strings.
List<String> _errors(RestSchema schema, Object? value) => [
  for (final error in schema.check(value)) '$error',
];

void main() {
  final task = _schema(
    {r'$ref': '#/components/schemas/Task'},
    {
      'Task': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'priority': {
            'anyOf': [
              {r'$ref': '#/components/schemas/Priority'},
              {'type': 'null'},
            ],
          },
          'projectId': {
            'type': 'string',
            'format': 'uuid',
            'pattern':
                r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          },
          'dueAt': {
            'type': ['string', 'null'],
            'format': 'date-time',
            'pattern':
                r'^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d+)?([Zz]|[+-]([01]\d|2[0-3]):[0-5]\d)$',
          },
          'tags': {
            'type': 'array',
            'items': {'type': 'string'},
          },
          'scores': {
            'type': 'object',
            'additionalProperties': {'type': 'integer'},
          },
        },
        'required': ['title', 'projectId'],
      },
      'Priority': {
        'type': 'string',
        'enum': ['low', 'high'],
      },
    },
  );

  test('accepts a matching value, extra keys and nulls where allowed', () {
    expect(
      _errors(task, {
        'title': 't',
        'projectId': '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b',
        'priority': null,
        'dueAt': null,
        'tags': ['a'],
        'scores': {'x': 1},
        '__className__': 'Task',
      }),
      isEmpty,
    );
  });

  test('points at each bad field', () {
    expect(
      _errors(task, {
        'title': null,
        'projectId': 'nope',
        'priority': 'urgent',
        'dueAt': '2026-06-31T00:00:00Z',
        'tags': ['a', 2, null],
        'scores': {'x': 'y'},
      }),
      [
        '#/title: Must not be null.',
        '#/projectId: Must be a UUID.',
        '#/priority: Must be one of: low, high.',
        '#/dueAt: Must be a date-time.',
        '#/tags/1: Must be a string.',
        '#/tags/2: Must not be null.',
        '#/scores/x: Must be an integer.',
      ],
    );
  });

  test('rejects a body of the wrong type', () {
    expect(_errors(task, [1]), ['#: Must be an object.']);
    expect(_errors(task, {'projectId': 1}), [
      '#/title: Required.',
      '#/projectId: Must be a string.',
    ]);
  });

  test('checks by-index enums and object bodies of loose fields', () {
    final fields = _schema({
      'type': 'object',
      'properties': {
        'size': {
          'type': 'integer',
          'enum': [0, 1],
        },
        'a/b': {'type': 'boolean'},
      },
      'required': ['size'],
    });
    expect(_errors(fields, {'size': 1}), isEmpty);
    expect(_errors(fields, {'size': 2, 'a/b': 'no'}), [
      '#/size: Must be one of: 0, 1.',
      '#/a~1b: Must be a boolean.',
    ]);
  });
}
