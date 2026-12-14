import 'dart:convert';

import 'package:serverpod/serverpod.dart';

/// The key Serverpod's model JSON uses to tag each object with its class.
const _classNameKey = '__className__';

/// Encodes [value] as JSON for a REST response.
///
/// Uses Serverpod's protocol encoding, so `serverOnly` fields are left out
/// exactly as on the RPC API. Every model JSON object carries a
/// `__className__` tag for Serverpod's Dart client; unless [includeClassNames]
/// is true, those tags are removed so REST callers get plain JSON.
String encodeRestJson(Object? value, {required bool includeClassNames}) {
  if (includeClassNames) return SerializationManager.encodeForProtocol(value);
  return JsonEncoder(
    (object) =>
        _withoutClassNames(SerializationManager.toEncodableForProtocol(object)),
  ).convert(value);
}

/// [json] with every `__className__` key removed, at any depth.
Object? _withoutClassNames(Object? json) => switch (json) {
  Map() => {
    for (final entry in json.entries)
      if (entry.key != _classNameKey)
        entry.key: _withoutClassNames(entry.value),
  },
  List() => [for (final item in json) _withoutClassNames(item)],
  _ => json,
};
