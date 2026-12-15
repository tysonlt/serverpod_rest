import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:serverpod_rest_generator/serverpod_rest_generator.dart';
import 'package:test/test.dart';

/// Absolute path of a fixture server package under `test/fixtures/`.
String _fixture(String name) => p.absolute('test', 'fixtures', name);

/// Where a fixture's routes are generated during a test.
String _output(String serverDir) =>
    p.join(serverDir, 'lib', 'src', 'generated_rest', 'api_routes.dart');

/// Deletes the `generated_rest` folder a test created in [serverDir].
void _cleanUp(String serverDir) {
  final dir = Directory(p.dirname(_output(serverDir)));
  if (dir.existsSync()) dir.deleteSync(recursive: true);
}

/// The `(Method.x, '/route')` pairs in a generated routes file.
List<String> _routes(String source) => [
  for (final m in RegExp(r"Method\.(\w+),\s*'([^']*)'").allMatches(source))
    '${m[1]!.toUpperCase()} ${m[2]}',
];

void main() {
  group('valid resources', () {
    final server = _fixture('good');
    late String source;

    setUpAll(() async {
      final errors = await generateRestRoutes(serverDir: server);
      expect(errors, isEmpty);
      source = File(_output(server)).readAsStringSync();
    });
    tearDownAll(() => _cleanUp(server));

    test('routes every method, ordered by resource route', () {
      expect(_routes(source), [
        'GET /v1/items',
        'GET /v1/items/:p2',
        'POST /v1/items',
        'PATCH /v1/items/:p2',
        'DELETE /v1/items/:p2',
        'POST /v1/items/:p2/archive',
        'GET /v1/items/live-changes',
        'GET /v1/items/chat',
        'GET /v1/items/ticks',
        'GET /v1/items/:p2/notes',
      ]);
    });

    test('binds query, path, body and body-field params', () {
      expect(source, contains("size: rest.query<_r0.Size?>('size')"));
      expect(source, contains("limit: rest.query<int?>('limit')"));
      expect(source, contains("id: rest.path<UuidValue>('p2', name: 'id')"));
      expect(source, contains('item: rest.body<String>()'));
      expect(source, contains('final spec = RestSpec(_openApiJson);'));
      expect(source, contains("bodySchema: spec.requestBody('v1ItemsCreate')"));
      expect(source, contains("name: rest.bodyField<String>('name')"));
      expect(source, contains("due: rest.bodyField<DateTime?>('due')"));
      expect(
        source,
        contains("itemId: rest.path<UuidValue>('p2', name: 'itemId')"),
      );
    });

    test('passes the Request and keeps RestResponse results', () {
      expect(source, contains('request: rest.request'));
      expect(source, contains('call: (rest) => v1Items.get('));
    });

    test('uses 201 for create and 204 for void methods', () {
      expect(source, contains('successStatus: 201'));
      expect(source, contains('successStatus: 204'));
      expect(source, contains('return null;'));
    });

    test('passes @RequireScopes as methodScopes', () {
      expect(source, contains("methodScopes: {Scope('write')}"));
    });

    test('serves Stream methods as WebSockets, or SSE with @Sse', () {
      expect(source, contains('v1Items.liveChanges(s,'));
      expect(source, contains('runSse('));
      expect(source, contains('runWebSocket<String>('));
      expect(source, contains('v1Items.chat(s, incoming)'));
      expect(source, contains('runWebSocket<Never>('));
      expect(source, contains('receivesMessages: false'));
      expect(source, contains('v1Items.ticks(s)'));
      expect('runSse('.allMatches(source), hasLength(1));
    });
  });

  group('OpenAPI', () {
    final server = _fixture('good');
    late Map<String, dynamic> spec;

    setUpAll(() async {
      expect(await generateRestRoutes(serverDir: server), isEmpty);
      final file = File(p.join(p.dirname(_output(server)), 'openapi.json'));
      spec = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    });
    tearDownAll(() => _cleanUp(server));

    /// The operation for [verb] on [path].
    Map<String, dynamic> op(String verb, String path) =>
        spec['paths'][path][verb] as Map<String, dynamic>;

    test('lists every route with Dart param names in the path', () {
      final operations = [
        for (final MapEntry(key: path, value: ops)
            in (spec['paths'] as Map<String, dynamic>).entries)
          for (final verb in (ops as Map<String, dynamic>).keys)
            '${verb.toUpperCase()} $path',
      ];
      expect(operations, [
        'GET /api/v1/items',
        'POST /api/v1/items',
        'GET /api/v1/items/{id}',
        'PATCH /api/v1/items/{id}',
        'DELETE /api/v1/items/{id}',
        'POST /api/v1/items/{id}/archive',
        'GET /api/v1/items/live-changes',
        'GET /api/v1/items/chat',
        'GET /api/v1/items/ticks',
        'GET /api/v1/items/{itemId}/notes',
      ]);
    });

    test('describes params, bodies and results', () {
      expect(op('get', '/api/v1/items')['parameters'], [
        {
          'name': 'size',
          'in': 'query',
          'required': false,
          'schema': {r'$ref': '#/components/schemas/Size'},
        },
        {
          'name': 'limit',
          'in': 'query',
          'required': false,
          'schema': {'type': 'integer', 'format': 'int64'},
        },
      ]);
      expect(op('patch', '/api/v1/items/{id}')['requestBody'], {
        'required': true,
        'content': {
          'application/json': {
            'schema': {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
                // Nullable body fields allow null; date-times carry an
                // enforced pattern.
                'due': {
                  'type': ['string', 'null'],
                  'format': 'date-time',
                  'pattern': startsWith('^'),
                },
              },
              'required': ['name'],
            },
          },
        },
      });
      expect(op('post', '/api/v1/items')['responses']['201']['content'], {
        'application/json': {
          'schema': {'type': 'string'},
        },
      });
      expect(op('delete', '/api/v1/items/{id}')['responses'], contains('204'));
      expect(spec['components']['schemas']['Size'], {
        'description':
            'Item sizes; declared here to test types from the resource file '
            'itself.',
        'type': 'string',
        'enum': ['small', 'large'],
      });
    });

    test('unwraps RestResponse and leaves the Request out', () {
      final get = op('get', '/api/v1/items/{id}');
      expect([for (final p in get['parameters'] as List) p['name']], ['id']);
      expect(get['responses']['200']['content'], {
        'application/json': {
          'schema': {'type': 'string'},
        },
      });
    });

    test('takes summaries from doc comments', () {
      expect(
        op('get', '/api/v1/items')['summary'],
        'Conventional `list` with query params.',
      );
    });

    test('marks only secured operations, with their scopes', () {
      expect(op('get', '/api/v1/items')['security'], isEmpty);
      expect(op('post', '/api/v1/items/{id}/archive')['security'], [
        {
          'bearerAuth': ['write'],
        },
      ]);
    });

    test('documents 404 only where a path param names a resource', () {
      expect(op('get', '/api/v1/items/{id}')['responses'], contains('404'));
      expect(op('get', '/api/v1/items')['responses'], isNot(contains('404')));
    });

    test('lists body schema errors in the problem schema', () {
      final problem = spec['components']['schemas']['Problem'];
      expect(problem['properties']['errors']['items']['required'], [
        'pointer',
        'detail',
      ]);
    });

    test('describes WebSockets with x-websocket', () {
      final chat = op('get', '/api/v1/items/chat');
      expect(chat['responses'], contains('101'));
      expect(chat['x-websocket']['incoming'], {'type': 'string'});
      final ticks = op('get', '/api/v1/items/ticks');
      expect(ticks['responses'], contains('101'));
      expect(ticks['x-websocket'], isNot(contains('incoming')));
      final sse = op('get', '/api/v1/items/live-changes');
      expect(sse['responses']['200']['content'], contains('text/event-stream'));
    });
  });

  group('invalid resources', () {
    final server = _fixture('bad');
    late List<GeneratorError> errors;

    setUpAll(() async {
      errors = await generateRestRoutes(serverDir: server);
    });
    tearDownAll(() => _cleanUp(server));

    test('writes nothing', () {
      expect(File(_output(server)).existsSync(), isFalse);
    });

    test('reports each problem with its method and line', () {
      final messages = errors.map((e) => e.toString()).toList();
      void expectError(String method, String text) => expect(
        messages,
        contains(
          allOf(
            matches(RegExp(r'broken_rest\.dart:\d+: ')),
            contains('BrokenRest.$method: '),
            contains(text),
          ),
        ),
      );

      expectError('search', 'neither a conventional name');
      expectError('list', 'query parameter "tags" must be');
      expectError('bySlug', 'path parameter ":slug" has no matching');
      expectError('move', 'path parameter "id" must be a non-nullable');
      expectError('create', 'every other parameter must come from the path');
      expectError('watch', 'the only positional parameter allowed');
      expectError('feed', 'served with GET');
      expectError('replace', 'must return a Future or a Stream');
      expectError('twice', 'more than one route annotation');
      expectError('bodyOnGet', 'needs a POST, PUT or PATCH route');
      expect(
        messages,
        contains(
          allOf(
            matches(RegExp(r'docs_rest\.dart:\d+: ')),
            contains('DocsRest.list: /api/docs is reserved'),
          ),
        ),
      );
      expectError('notAStream', 'only a Stream method can be @Sse');
      expectError('talk', 'an @Sse method cannot take incoming messages');
      expect(errors, hasLength(13));
    });
  });

  test(
    'the example server\'s checked-in routes and spec are up to date',
    () async {
      final server = p.absolute('..', '..', 'example', 'example_server');
      final checked = File(_output(server));
      final fresh = p.join(p.dirname(checked.path), 'api_routes.test.dart');
      addTearDown(() {
        if (File(fresh).existsSync()) File(fresh).deleteSync();
      });

      final freshSpec = p.join(p.dirname(checked.path), 'openapi.test.json');
      addTearDown(() {
        if (File(freshSpec).existsSync()) File(freshSpec).deleteSync();
      });

      final errors = await generateRestRoutes(
        serverDir: server,
        outputPath: fresh,
        openApiPath: freshSpec,
      );
      expect(errors, isEmpty);
      expect(File(fresh).readAsStringSync(), checked.readAsStringSync());
      expect(
        File(freshSpec).readAsStringSync(),
        File(
          p.join(p.dirname(checked.path), 'openapi.json'),
        ).readAsStringSync(),
      );
    },
  );

  test('model schemas follow Serverpod\'s model analyzer: inherited fields, '
      'JSON keys, enum serialization', () {
    final file = p.absolute(
      '..',
      '..',
      'example',
      'example_server',
      'lib',
      'src',
      'generated_rest',
      'openapi.json',
    );
    final schemas =
        (jsonDecode(File(file).readAsStringSync())
                as Map<String, dynamic>)['components']['schemas']
            as Map<String, dynamic>;
    // TaskEvent extends LiveEvent, which declares occurredAt.
    expect(schemas['TaskEvent']['properties'].keys, ['occurredAt', 'task']);
    expect(schemas['TaskEvent']['required'], ['occurredAt', 'task']);
    // ChatMessage.sentAt has jsonKey=sent_at.
    expect(schemas['ChatMessage']['properties'].keys, [
      'text',
      'sender',
      'sent_at',
    ]);
    // A defaulted field is optional; enums are by name.
    expect(schemas['Task']['required'], ['projectId', 'title']);
    expect(schemas['TaskPriority']['enum'], ['low', 'normal', 'high']);
  });
}
