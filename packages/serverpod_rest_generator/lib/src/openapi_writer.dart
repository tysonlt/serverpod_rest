import 'dart:convert';

import 'json_schema.dart';
import 'model.dart';

/// The path all REST routes are mounted under (see `writeRoutesFile`).
const _mount = '/api';

/// The RFC 9457 problem body every error response carries.
const JsonSchema _problemSchema = {
  'type': 'object',
  'description': 'RFC 9457 problem details.',
  'properties': {
    'type': {'type': 'string'},
    'title': {'type': 'string'},
    'status': {'type': 'integer'},
    'detail': {'type': 'string'},
    'param': {
      'type': 'string',
      'description': 'The Dart parameter that was missing or invalid.',
    },
    'exception': {
      'type': 'string',
      'description': 'Class of a Serverpod exception thrown by the method.',
    },
    'data': {
      'type': 'object',
      'description': 'Fields of that Serverpod exception.',
    },
    'errors': {
      'type': 'array',
      'description': 'Where the request body does not match its schema.',
      'items': {
        'type': 'object',
        'properties': {
          'pointer': {
            'type': 'string',
            'description': 'JSON Pointer into the body, e.g. `#/title`.',
          },
          'detail': {'type': 'string'},
        },
        'required': ['pointer', 'detail'],
      },
    },
  },
  'required': ['type', 'status'],
};

/// Writes an OpenAPI 3.1 document describing [resources].
///
/// [title] and [version] fill `info`; [schemas] holds the model and enum
/// components the resources reference. Server-Sent Events are described as a
/// `text/event-stream` response with the item schema in `x-sse-item`;
/// WebSockets, which OpenAPI cannot express, as a 101 response with
/// `x-websocket` holding the incoming and outgoing message schemas.
String writeOpenApi(
  List<RestResource> resources,
  JsonSchemaBuilder schemas, {
  required String title,
  required String version,
}) {
  final paths = <String, Map<String, Object?>>{};
  for (final resource in resources) {
    for (final method in resource.methods) {
      final path = _openApiPath(method);
      (paths[path] ??= {})[method.verb.name] = _operation(resource, method);
    }
  }
  final document = {
    'openapi': '3.1.0',
    'info': {'title': title, 'version': version},
    // Relative: the paths already include the mount point, so tools resolve
    // them against whichever host serves the document.
    'servers': [
      {'url': '/'},
    ],
    'tags': [
      for (final resource in resources)
        {'name': resource.className, 'description': ?resource.docs},
    ],
    'paths': paths,
    'components': {
      'schemas': {...schemas.components, 'Problem': _problemSchema},
      'responses': {
        'Problem': {
          'description': 'Error, as RFC 9457 problem details.',
          'content': {
            'application/problem+json': {
              'schema': {r'$ref': '#/components/schemas/Problem'},
            },
          },
        },
      },
      'securitySchemes': {
        'bearerAuth': {'type': 'http', 'scheme': 'bearer'},
      },
    },
  };
  return '${const JsonEncoder.withIndent('  ').convert(document)}\n';
}

/// [method]'s route in OpenAPI form: under the mount point, with Relic's
/// positional `:p2` params replaced by `{dartName}`.
String _openApiPath(RestMethod method) {
  var path = method.route;
  for (final param in method.params) {
    if (param.routeParam case final routeParam?) {
      path = path.replaceFirst(':$routeParam', '{${param.name}}');
    }
  }
  return '$_mount$path';
}

/// The OpenAPI operation for [method] of [resource].
Map<String, Object?> _operation(RestResource resource, RestMethod method) {
  final docs = method.docs?.split('\n\n');
  // Unknown resource access (null) is treated as secured.
  final secured =
      resource.requireLogin != false ||
      (resource.requiredScopes?.isNotEmpty ?? true) ||
      method.scopes.isNotEmpty;
  final scopes = [...?resource.requiredScopes, ...method.scopes];
  final problem = {r'$ref': '#/components/responses/Problem'};

  return {
    'operationId': operationId(resource, method),
    'tags': [resource.className],
    'summary': ?docs?.first,
    if (docs != null && docs.length > 1)
      'description': docs.skip(1).join('\n\n'),
    'parameters': [
      for (final param in method.params)
        if (param.source == ParamSource.path ||
            param.source == ParamSource.query)
          {
            'name': param.name,
            'in': param.source == ParamSource.path ? 'path' : 'query',
            'required': param.source == ParamSource.path || param.required,
            'schema': param.schema,
          },
    ],
    'requestBody': ?_requestBody(method),
    'responses': {
      ..._success(method),
      '400': problem,
      if (secured) ...{'401': problem, '403': problem},
      if (method.params.any((p) => p.source == ParamSource.path))
        '404': problem,
      // A Serverpod exception thrown by the method.
      if (!method.isStream) '409': problem,
      '500': problem,
    },
    'security': secured
        ? [
            {'bearerAuth': scopes.whereType<String>().toList()},
          ]
        : <Object>[],
    if (method.isWebSocket)
      'x-websocket': {
        'auth': 'First message: {"token": "<bearer token>"}.',
        'incoming': ?method.incomingSchema,
        'outgoing': ?method.resultSchema,
      },
  };
}

/// The OpenAPI `operationId` of [method], e.g. `v1ProjectsCreate`.
String operationId(RestResource resource, RestMethod method) =>
    '${resource.variableName}'
    '${method.name[0].toUpperCase()}${method.name.substring(1)}';

/// Whether [method] takes a JSON request body.
bool takesBody(RestMethod method) => method.params.any(
  (p) => p.source == ParamSource.body || p.source == ParamSource.bodyField,
);

/// The request body of [method]: the `@FromBody` param's schema, or an
/// object of its body-field params; `null` when it takes no body.
Map<String, Object?>? _requestBody(RestMethod method) {
  final body = method.params.where((p) => p.source == ParamSource.body);
  final fields = method.params.where((p) => p.source == ParamSource.bodyField);
  final JsonSchema schema;
  final bool required;
  if (body.isNotEmpty) {
    schema = body.single.schema;
    required = body.single.required;
  } else if (fields.isNotEmpty) {
    final requiredFields = [
      for (final field in fields)
        if (field.required) field.name,
    ];
    schema = {
      'type': 'object',
      'properties': {for (final field in fields) field.name: field.schema},
      if (requiredFields.isNotEmpty) 'required': requiredFields,
    };
    required = requiredFields.isNotEmpty;
  } else {
    return null;
  }
  return {
    'required': required,
    'content': {
      'application/json': {'schema': schema},
    },
  };
}

/// The success responses of [method].
Map<String, Object?> _success(RestMethod method) {
  final result = method.resultSchema;
  if (method.isWebSocket) {
    return {
      '101': {'description': 'Switched to a WebSocket; see x-websocket.'},
    };
  }
  if (method.isStream) {
    return {
      '200': {
        'description':
            'Server-Sent Events: `event: <ClassName>` and `data: <JSON>` '
            '(schema in x-sse-item), plus `: ping` comments.',
        'content': {
          'text/event-stream': {
            'schema': {'type': 'string'},
            'x-sse-item': ?result,
          },
        },
      },
    };
  }
  if (result == null)
    return {
      '204': {'description': 'No content.'},
    };
  return {
    '${method.successStatus}': {
      'description': 'OK.',
      'content': {
        'application/json': {'schema': result},
      },
    },
    if (method.resultNullable) '204': {'description': 'No result.'},
  };
}
