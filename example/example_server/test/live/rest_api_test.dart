/// End-to-end checks of the REST, Server-Sent Events and WebSocket routes.
///
/// Runs against a server that is already up: start it with
/// `serverpod start -- --apply-migrations`, then `dart test test/live`.
@Tags(['live'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Where the REST routes are mounted on the running web server.
const _mount = 'http://localhost:8182/api';

/// Base URL of the example's v1 REST routes.
const _api = '$_mount/v1';

/// One HTTP response: status, content type, headers and body text.
typedef _Reply = ({
  int status,
  String? type,
  HttpHeaders headers,
  String body,
});

/// Sends a [method] request to [path] (below [base]) with an optional bearer
/// [token], extra request [headers] and JSON-encoded [body] (a string is
/// sent as is).
Future<_Reply> _call(
  String method,
  String path, {
  String? token,
  Map<String, String> headers = const {},
  Object? body,
  String base = _api,
}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse('$base$path'));
    if (token != null) request.headers.set('authorization', 'Bearer $token');
    headers.forEach(request.headers.set);
    if (body != null) request.write(body is String ? body : jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    return (
      status: response.statusCode,
      type: response.headers.contentType?.mimeType,
      headers: response.headers,
      body: text,
    );
  } finally {
    client.close();
  }
}

/// [reply]'s body decoded as JSON.
dynamic _json(_Reply reply) => jsonDecode(reply.body);

/// Expects [reply] to be an RFC 9457 problem with [status] and the given
/// members (`null` [detail] means no `detail` member).
void _expectProblem(
  _Reply reply,
  int status, {
  required String title,
  String? detail,
  String? param,
  List<Map<String, String>>? errors,
}) {
  expect(reply.status, status);
  expect(reply.type, 'application/problem+json');
  expect(_json(reply), {
    'type': 'about:blank',
    'title': title,
    'status': status,
    'detail': ?detail,
    'param': ?param,
    'errors': ?errors,
  });
}

/// An open WebSocket to [path] and everything it has received.
class _Socket {
  /// The connection.
  final WebSocket ws;

  /// Messages received so far, decoded as JSON.
  final received = <dynamic>[];

  /// Completes when the connection has closed, from either side.
  final _done = Completer<void>();

  /// Wraps [ws] and starts collecting its messages.
  _Socket._(this.ws) {
    ws.listen(
      (message) => received.add(jsonDecode(message as String)),
      onDone: _done.complete,
    );
  }

  /// Connects to [path] and, when [auth] is given, sends it as the first
  /// message.
  static Future<_Socket> open(String path, {Object? auth}) async {
    final socket = _Socket._(
      await WebSocket.connect('${_api.replaceFirst('http', 'ws')}$path'),
    );
    if (auth != null) socket.ws.add(jsonEncode(auth));
    return socket;
  }

  /// Waits for the server to close the socket and returns its close code.
  ///
  /// Waits on the incoming stream, not `ws.done`: for a client that never
  /// sent anything, `ws.done` was observed not to complete after the server
  /// closed.
  Future<int?> closed() async {
    await _done.future.timeout(const Duration(seconds: 15));
    return ws.closeCode;
  }
}

/// Waits until [condition] holds, polling briefly, or fails after 5 s.
Future<void> _eventually(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Timed out waiting.');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  late String projectId;

  setUpAll(() async {
    try {
      await _call('GET', '/projects');
    } on SocketException {
      fail('No server on localhost:8182: run `serverpod start` first.');
    }
    final created = await _call(
      'POST',
      '/projects',
      token: 'writer',
      body: {'name': 'Live test'},
    );
    expect(created.status, 201);
    projectId = _json(created)['id'] as String;
  });

  tearDownAll(() => _call('DELETE', '/projects/$projectId', token: 'writer'));

  group('REST', () {
    test('reads, updates and archives a project', () async {
      final one = await _call('GET', '/projects/$projectId', token: 'reader');
      expect(one.status, 200);
      expect(_json(one), {
        'id': projectId,
        'name': 'Live test',
        'archived': false,
      });

      final renamed = await _call(
        'PATCH',
        '/projects/$projectId',
        token: 'writer',
        body: {'name': 'Live renamed'},
      );
      expect(_json(renamed)['name'], 'Live renamed');

      final archived = await _call(
        'POST',
        '/projects/$projectId/archive',
        token: 'writer',
      );
      expect(_json(archived)['archived'], isTrue);

      final renameArchived = await _call(
        'PATCH',
        '/projects/$projectId',
        token: 'writer',
        body: {'name': 'Too late'},
      );
      expect(renameArchived.status, 409);
      expect(renameArchived.type, 'application/problem+json');
      expect(_json(renameArchived), {
        'type': 'about:blank',
        'title': 'Conflict',
        'status': 409,
        'exception': 'ProjectArchivedException',
        'data': {'projectId': projectId},
      });

      final list = await _call(
        'GET',
        '/projects?archived=true',
        token: 'reader',
      );
      expect(
        (_json(list) as List).map((p) => p['id']),
        contains(projectId),
      );
    });

    test(
      'sets Location on create and answers If-None-Match with 304',
      () async {
        final created = await _call(
          'POST',
          '/projects',
          token: 'writer',
          body: {'name': 'Cached'},
        );
        final id = _json(created)['id'] as String;
        addTearDown(() => _call('DELETE', '/projects/$id', token: 'writer'));
        expect(created.status, 201);
        expect(created.headers.value('location'), '/api/v1/projects/$id');

        final first = await _call('GET', '/projects/$id', token: 'reader');
        final etag = first.headers.value('etag');
        expect(first.status, 200);
        expect(etag, startsWith('W/"'));

        final again = await _call(
          'GET',
          '/projects/$id',
          token: 'reader',
          headers: {'if-none-match': etag!},
        );
        expect(again.status, 304);
        expect(again.body, isEmpty);
        expect(again.headers.value('etag'), etag);

        final stale = await _call(
          'GET',
          '/projects/$id',
          token: 'reader',
          headers: {'if-none-match': 'W/"other"'},
        );
        expect(stale.status, 200);
      },
    );

    test('serves the OpenAPI description and the docs page', () async {
      final spec = await _call('GET', '/openapi.json', base: _mount);
      expect(spec.status, 200);
      expect(spec.type, 'application/json');
      expect(
        _json(spec),
        jsonDecode(
          File('lib/src/generated_rest/openapi.json').readAsStringSync(),
        ),
      );

      final docs = await _call('GET', '/docs', base: _mount);
      expect(docs.status, 200);
      expect(docs.type, 'text/html');
      expect(docs.body, contains("url: 'openapi.json'"));
    });

    test('creates and filters nested tasks', () async {
      final task = await _call(
        'POST',
        '/projects/$projectId/tasks',
        token: 'writer',
        body: {
          'title': 'T',
          'priority': 'high',
          'dueAt': '2026-12-20T00:00:00Z',
        },
      );
      expect(task.status, 201);
      final taskId = _json(task)['id'];

      final high = await _call(
        'GET',
        '/projects/$projectId/tasks?priority=high',
        token: 'reader',
      );
      expect((_json(high) as List).map((t) => t['id']), [taskId]);

      final one = await _call(
        'GET',
        '/projects/$projectId/tasks/$taskId',
        token: 'reader',
      );
      expect(_json(one)['dueAt'], '2026-12-20T00:00:00.000Z');
    });

    test('checks auth', () async {
      _expectProblem(
        await _call('GET', '/projects'),
        401,
        title: 'Unauthorized',
        detail: 'Not authenticated.',
      );
      _expectProblem(
        await _call('DELETE', '/projects/$projectId', token: 'reader'),
        403,
        title: 'Forbidden',
        detail: 'Insufficient access.',
      );
    });

    test('rejects bad input as problems naming the Dart param', () async {
      _expectProblem(
        await _call('GET', '/projects/nope', token: 'reader'),
        400,
        title: 'Bad Request',
        detail: 'Invalid value for "id".',
        param: 'id',
      );
      _expectProblem(
        await _call(
          'GET',
          '/projects/$projectId/tasks?priority=urgent',
          token: 'reader',
        ),
        400,
        title: 'Bad Request',
        detail: 'Invalid value for "priority".',
        param: 'priority',
      );
      _expectProblem(
        await _call(
          'POST',
          '/projects/$projectId/tasks',
          token: 'writer',
          body: {'priority': 'urgent', 'dueAt': 'soon'},
        ),
        400,
        title: 'Bad Request',
        detail: 'Request body does not match its schema.',
        errors: [
          {'pointer': '#/title', 'detail': 'Required.'},
          {
            'pointer': '#/priority',
            'detail': 'Must be one of: low, normal, high.',
          },
          {'pointer': '#/dueAt', 'detail': 'Must be a date-time.'},
        ],
      );
      _expectProblem(
        await _call('POST', '/projects', token: 'writer', body: '{nope'),
        400,
        title: 'Bad Request',
        detail: 'Request body is not valid JSON.',
      );
    });

    test('answers 404 for a missing project', () async {
      final missing = await _call(
        'GET',
        '/projects/01a27377-0000-7000-8000-000000000000',
        token: 'reader',
      );
      _expectProblem(
        missing,
        404,
        title: 'Not Found',
        detail: 'Project 01a27377-0000-7000-8000-000000000000 not found.',
      );
    });
  });

  group('Server-Sent Events', () {
    /// Opens `/live/events` (with [query]) and collects its lines.
    Future<(HttpClient, List<String>)> listen(String query) async {
      final client = HttpClient();
      final request = await client.getUrl(Uri.parse('$_api/live/events$query'));
      request.headers.set('authorization', 'Bearer reader');
      final response = await request.close();
      expect(response.statusCode, 200);
      final lines = <String>[];
      response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(lines.add, onError: (_) {});
      return (client, lines);
    }

    test('delivers each event as it happens, filtered by project', () async {
      final (all, allLines) = await listen('');
      final (other, otherLines) = await listen(
        '?projectId=01a27377-0000-7000-8000-000000000000',
      );
      addTearDown(() {
        all.close(force: true);
        other.close(force: true);
      });
      await _eventually(() => allLines.contains(': connected'));

      await _call(
        'POST',
        '/projects/$projectId/tasks',
        token: 'writer',
        body: {'title': 'Streamed'},
      );
      await _eventually(() => allLines.contains('event: TaskEvent'));
      final data = allLines.firstWhere((l) => l.startsWith('data: '));
      expect(jsonDecode(data.substring(6))['task']['title'], 'Streamed');
      expect(otherLines, isNot(contains('event: TaskEvent')));
    });

    test('needs a token', () async {
      _expectProblem(
        await _call('GET', '/live/events'),
        401,
        title: 'Unauthorized',
        detail: 'Not authenticated.',
      );
    });
  });

  group('WebSocket', () {
    test('relays messages between clients in a room', () async {
      final a = await _Socket.open(
        '/chat/join?room=t',
        auth: {'token': 'writer'},
      );
      final b = await _Socket.open(
        '/chat/join?room=t',
        auth: {'token': 'reader'},
      );
      addTearDown(() {
        a.ws.close();
        b.ws.close();
      });
      await Future<void>.delayed(const Duration(milliseconds: 300));

      a.ws.add(jsonEncode({'text': 'hi'}));
      // The server sets sender, and sentAt under its JSON key sent_at.
      final expected = {
        'text': 'hi',
        'sender': 'writer',
        'sent_at': isA<String>(),
      };
      await _eventually(() => a.received.isNotEmpty && b.received.isNotEmpty);
      expect(a.received, [expected]);
      expect(b.received, [expected]);
    });

    test('closes with 4401 for a bad or missing token', () async {
      final bad = await _Socket.open('/chat/join?room=t', auth: {'token': 'x'});
      expect(await bad.closed(), 4401);
      final none = await _Socket.open('/chat/join?room=t', auth: {});
      expect(await none.closed(), 4401);
      final malformed = await _Socket.open('/chat/join?room=t', auth: 'hello');
      expect(await malformed.closed(), 4401);
    });

    test('closes with 4400 for an invalid message', () async {
      final socket = await _Socket.open(
        '/chat/join?room=t',
        auth: {'token': 'writer'},
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      socket.ws.add(jsonEncode({'nope': 1}));
      expect(await socket.closed(), 4400);
    });

    test('closes a send-only socket with 4400 on any message', () async {
      final socket = await _Socket.open(
        '/live/feed',
        auth: {'token': 'reader'},
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      socket.ws.add(jsonEncode({'hello': 1}));
      expect(await socket.closed(), 4400);
      expect(socket.ws.closeReason, 'This socket takes no messages.');
    });

    test('closes with 4415 for a binary message', () async {
      final socket = await _Socket.open(
        '/chat/join?room=t',
        auth: {'token': 'writer'},
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      socket.ws.add([1, 2, 3]);
      expect(await socket.closed(), 4415);
    });

    test('closes with 4401 when no auth message arrives in 10 s', () async {
      final socket = await _Socket.open('/chat/join?room=t');
      expect(await socket.closed(), 4401);
    }, timeout: const Timeout(Duration(seconds: 20)));
  });
}
