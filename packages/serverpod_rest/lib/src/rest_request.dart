import 'dart:convert';

import 'package:serverpod/serverpod.dart';

import 'rest_exception.dart';
import 'rest_schema.dart';

/// Typed access to one REST call's path params, query string and JSON body.
///
/// Generated routes use this to turn raw request values into the typed
/// arguments of a [RestEndpoint] method. All decoding goes through the
/// project's serialization manager, so models, enums, `UuidValue` and
/// `DateTime` behave exactly as they do for RPC endpoints.
class RestRequest {
  /// The underlying Relic request.
  final Request request;

  final SerializationManager _protocol;
  final Object? _body;

  RestRequest._(this.request, this._protocol, this._body);

  /// Reads [request]'s body as JSON (when [readBody] is true) and wraps it.
  ///
  /// An empty body reads as `null`; invalid JSON, or a body that does not
  /// match [bodySchema], is a 400.
  static Future<RestRequest> read(
    Session session,
    Request request, {
    required bool readBody,
    RestSchema? bodySchema,
  }) async {
    Object? body;
    if (readBody) {
      try {
        final text = await request.readAsString();
        if (text.trim().isNotEmpty) body = jsonDecode(text);
      } on FormatException {
        // Bad UTF-8 or bad JSON.
        throw const RestException.badRequest('Request body is not valid JSON.');
      }
    }
    final errors = body == null ? null : bodySchema?.check(body);
    if (errors != null && errors.isNotEmpty) {
      throw RestException.badRequest(
        'Request body does not match its schema.',
        errors: errors,
      );
    }
    return RestRequest._(request, session.server.serializationManager, body);
  }

  /// The path param [param] (from `:param` in the route), decoded as [T].
  ///
  /// Generated routes name Relic params by position (`p2`), so [name] is the
  /// Dart parameter name used in error messages; it defaults to [param].
  T path<T>(String param, {String? name}) {
    final label = name ?? param;
    final raw = request.rawPathParameters[Symbol(param)];
    if (raw == null) {
      throw RestException.badRequest(
        'Missing path parameter "$label".',
        param: label,
      );
    }
    return _fromText<T>(label, raw);
  }

  /// The query param [name] decoded as [T]; `null` when absent and [T] is nullable.
  T query<T>(String name) {
    final raw = request.url.queryParameters[name];
    if (raw == null) return _missing<T>(name);
    return _fromText<T>(name, raw);
  }

  /// The whole JSON body decoded as [T].
  T body<T>() {
    if (_body == null) return _missing<T>('body');
    return _decode<T>('body', _body);
  }

  /// The key [name] of a JSON-object body decoded as [T].
  T bodyField<T>(String name) {
    final body = _body;
    if (body != null && body is! Map<String, dynamic>) {
      throw const RestException.badRequest(
        'Request body must be a JSON object.',
      );
    }
    final value = (body as Map<String, dynamic>?)?[name];
    if (value == null) return _missing<T>(name);
    return _decode<T>(name, value);
  }

  /// Returns `null` for a nullable [T], otherwise reports [name] as missing.
  T _missing<T>(String name) {
    if (null is T) return null as T;
    throw RestException.badRequest(
      'Missing required parameter "$name".',
      param: name,
    );
  }

  /// Decodes text from a path or query string into [T].
  ///
  /// Numbers and booleans are parsed first because the serialization manager
  /// expects their JSON form; everything else (String, UuidValue, DateTime,
  /// enums) is already in its JSON string form.
  T _fromText<T>(String name, String raw) {
    Object? json = raw;
    if (_isType<T, int?>()) {
      json = int.tryParse(raw);
    } else if (_isType<T, double?>()) {
      json = double.tryParse(raw);
    } else if (_isType<T, bool?>()) {
      json = switch (raw) {
        'true' => true,
        'false' => false,
        _ => null,
      };
    }
    if (json == null) {
      throw RestException.badRequest(
        'Invalid value for "$name": "$raw".',
        param: name,
      );
    }
    return _decode<T>(name, json);
  }

  /// Decodes a JSON value into [T]; any decoding failure is a 400.
  T _decode<T>(String name, Object? json) {
    try {
      return _protocol.deserialize<T>(json);
    } catch (_) {
      throw RestException.badRequest('Invalid value for "$name".', param: name);
    }
  }

  /// True when [T] is [S] or a subtype of it (e.g. `int` for `int?`).
  static bool _isType<T, S>() => <T>[] is List<S>;
}
