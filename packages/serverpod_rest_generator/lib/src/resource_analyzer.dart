import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:path/path.dart' as p;

import 'json_schema.dart';
import 'model.dart';
import 'route_path.dart';

/// Conventional method names, with the verb and route each maps to.
const _conventions = <String, (HttpVerb, String)>{
  'list': (HttpVerb.get, ''),
  'get': (HttpVerb.get, '/:id'),
  'create': (HttpVerb.post, ''),
  'update': (HttpVerb.patch, '/:id'),
  'replace': (HttpVerb.put, '/:id'),
  'delete': (HttpVerb.delete, '/:id'),
};

/// The types allowed in a URL path or query string, for error messages.
const _simpleTypes =
    'String, int, double, bool, UuidValue, DateTime or an enum';

/// Reads `*_rest.dart` files with the Dart analyzer and describes their routes.
///
/// Problems are collected in [errors] rather than thrown, so one run reports
/// every problem in every file.
class ResourceAnalyzer {
  /// Absolute path of the `lib/src/api` folder.
  final String apiDir;

  /// Absolute path of the folder the generated file is written to.
  final String outputDir;

  /// Every problem found so far.
  final errors = <GeneratorError>[];

  /// Import URIs, relative to the generated file, of libraries that declare
  /// the parameter types the generated code names.
  final typeImports = <String>{};

  /// Builds the JSON Schemas of parameter and result types, for OpenAPI.
  final JsonSchemaBuilder schemas;

  final AnalysisContextCollection _collection;

  /// Creates an analyzer for the resources under [apiDir].
  ResourceAnalyzer({
    required this.apiDir,
    required this.outputDir,
    required this.schemas,
  }) : _collection = AnalysisContextCollection(includedPaths: [apiDir]);

  /// Releases the analyzer's resources.
  Future<void> dispose() => _collection.dispose();

  /// Describes the resource in [file], imported with [prefix] by the
  /// generated code; returns `null` (and records errors) when it is invalid.
  Future<RestResource?> analyze(String file, String prefix) async {
    final result = await _collection
        .contextFor(file)
        .currentSession
        .getResolvedLibrary(file);
    if (result is! ResolvedLibraryResult) {
      errors.add(GeneratorError(file, null, 'Could not be analyzed.'));
      return null;
    }
    final errorCount = errors.length;
    for (final unit in result.units) {
      for (final diagnostic in unit.diagnostics) {
        if (diagnostic.severity != Severity.error) continue;
        final line = unit.lineInfo.getLocation(diagnostic.offset).lineNumber;
        errors.add(GeneratorError(unit.path, line, diagnostic.message));
      }
    }
    if (errors.length > errorCount) return null;

    final library = result.element;
    final classes = library.classes.where(_isRestEndpoint).toList();
    if (classes.length != 1) {
      errors.add(
        GeneratorError(
          file,
          null,
          'Must declare exactly one class extending RestEndpoint '
          '(found ${classes.length}).',
        ),
      );
      return null;
    }
    final resourceClass = classes.single;
    final segments = resourceSegments(p.relative(file, from: apiDir));
    final context = _ResourceContext(
      file: file,
      library: library,
      className: resourceClass.name!,
      segments: segments,
      prefix: prefix,
    );

    final methods = <RestMethod>[];
    for (final method in resourceClass.methods) {
      if (!method.isPublic || method.isStatic || method.isOperator) continue;
      final described = _method(context, method);
      if (described != null) methods.add(described);
    }
    if (errors.length > errorCount) return null;

    final access = _AccessGetters(resourceClass);
    for (final unit in result.units) {
      unit.unit.accept(access);
    }
    return RestResource(
      className: context.className,
      importUri: _importUriFor(file),
      prefix: prefix,
      route: RelicRoute(segments).path,
      variableName: variableNameFor(segments),
      methods: methods,
      docs: JsonSchemaBuilder.docs(resourceClass),
      requireLogin: access.requireLogin,
      requiredScopes: access.requiredScopes,
    );
  }

  /// Describes one public [method], or returns `null` after recording why it
  /// cannot be served.
  RestMethod? _method(_ResourceContext context, MethodElement method) {
    final name = method.name!;
    final offset = method.firstFragment.offset;
    final line = method.firstFragment.libraryFragment.lineInfo
        .getLocation(offset)
        .lineNumber;
    final errorCount = errors.length;
    void fail(String message) => errors.add(
      GeneratorError(
        context.file,
        line,
        '${context.className}.$name: $message',
      ),
    );

    final annotated = _routeAnnotations(method).toList();
    if (annotated.length > 1) {
      fail('has more than one route annotation.');
      return null;
    }
    final returnType = method.returnType;
    final isStream =
        returnType is InterfaceType && returnType.isDartAsyncStream;
    // The result: T of Future<T> or Future<RestResponse<T>>, or the item
    // type of Stream<T>.
    DartType? result;
    var customResponse = false;
    if (returnType is InterfaceType &&
        (returnType.isDartAsyncFuture || isStream)) {
      result = returnType.typeArguments.single;
      if (!isStream && result is InterfaceType && _isRestResponse(result)) {
        result = result.typeArguments.single;
        customResponse = true;
      }
    } else {
      fail('must return a Future or a Stream.');
    }
    final returnsVoid = !isStream && result is VoidType;

    final (HttpVerb, String)? route;
    if (annotated.isNotEmpty) {
      route = annotated.single;
    } else if (isStream) {
      route = (HttpVerb.get, '/${kebabCase(name)}');
    } else {
      route = _conventions[name];
    }
    if (route == null) {
      fail(
        'is public but neither a conventional name '
        '(${_conventions.keys.join(', ')}), a Stream method, nor annotated '
        'with @Get/@Post/@Put/@Patch/@Delete.',
      );
      return null;
    }
    final (verb, path) = route;
    final isSse = _restAnnotations(method).any((a) => a.$1 == 'Sse');
    if (isSse && !isStream) fail('only a Stream method can be @Sse.');
    if (isStream && verb != HttpVerb.get) {
      fail('returns a Stream, so it is served with GET; use @Get(...).');
    }

    final formals = method.formalParameters;
    if (formals.isEmpty ||
        !formals.first.isPositional ||
        !_isSession(formals.first.type)) {
      fail('the first parameter must be a positional Session.');
      return null;
    }

    final RelicRoute relicRoute;
    try {
      relicRoute = RelicRoute([...context.segments, ...methodSegments(path)]);
    } on FormatException catch (e) {
      fail(e.message);
      return null;
    }
    if (_reservedPaths.contains(relicRoute.path)) {
      fail('/api${relicRoute.path} is reserved for the served API docs.');
    }

    var namedFormals = formals.skip(1);
    String? incomingTypeCode;
    DartType? incomingType;
    if (formals.length > 1 && formals[1].isPositional) {
      final incoming = formals[1].type;
      incomingType = incoming;
      if (!isStream ||
          incoming is! InterfaceType ||
          !incoming.isDartAsyncStream) {
        fail(
          'the only positional parameter allowed after Session is the '
          'incoming Stream<T> of a WebSocket method, which returns a Stream.',
        );
        return null;
      }
      if (isSse) {
        fail(
          'an @Sse method cannot take incoming messages; remove @Sse to '
          'serve it as a WebSocket.',
        );
        return null;
      }
      incomingTypeCode = _typeCode(incoming.typeArguments.single, context);
      if (incomingTypeCode == null) {
        fail(
          'the incoming message type must be declared in the resource file '
          'or in a library it imports without a prefix.',
        );
        return null;
      }
      namedFormals = formals.skip(2);
    }

    final params = <RestParam>[];
    for (final formal in namedFormals) {
      final paramName = formal.name!;
      if (!formal.isNamed) {
        fail('parameter "$paramName" must be a named parameter.');
        continue;
      }
      if (_isRequest(formal.type)) {
        params.add(
          RestParam(
            name: paramName,
            typeCode: 'Request',
            source: ParamSource.request,
            schema: const {},
            required: true,
          ),
        );
        continue;
      }
      final typeCode = _typeCode(formal.type, context);
      if (typeCode == null) {
        fail(
          'the type of "$paramName" must be declared in the resource file or '
          'in a library it imports without a prefix.',
        );
        continue;
      }
      final fromBody = _restAnnotations(formal).any((a) => a.$1 == 'FromBody');
      final routeParam = relicRoute.routeParams[paramName];
      final ParamSource source;
      if (routeParam != null) {
        if (fromBody) fail('path parameter "$paramName" cannot be @FromBody.');
        if (!_isSimple(formal.type) || _isNullable(formal.type)) {
          fail(
            'path parameter "$paramName" must be a non-nullable $_simpleTypes.',
          );
        }
        source = ParamSource.path;
      } else if (fromBody) {
        if (!verb.hasBody || isStream) {
          fail('@FromBody "$paramName" needs a POST, PUT or PATCH route.');
        }
        source = ParamSource.body;
      } else if (verb.hasBody) {
        source = ParamSource.bodyField;
      } else {
        if (!_isSimple(formal.type)) {
          fail('query parameter "$paramName" must be a $_simpleTypes.');
        }
        source = ParamSource.query;
      }
      params.add(
        RestParam(
          name: paramName,
          typeCode: typeCode,
          source: source,
          routeParam: routeParam,
          schema: source == ParamSource.bodyField
              ? schemas.valueSchemaFor(formal.type)
              : schemas.schemaFor(formal.type),
          required: !JsonSchemaBuilder.isNullable(formal.type),
        ),
      );
    }

    for (final routeParam in relicRoute.routeParams.keys) {
      if (!params.any((param) => param.name == routeParam)) {
        fail('path parameter ":$routeParam" has no matching named parameter.');
      }
    }
    final bodyCount = params.where((p) => p.source == ParamSource.body).length;
    if (bodyCount > 1) fail('only one parameter can be @FromBody.');
    if (bodyCount == 1 &&
        params.any((p) => p.source == ParamSource.bodyField)) {
      fail(
        'with a @FromBody parameter, every other parameter must come from '
        'the path.',
      );
    }
    if (errors.length > errorCount || result == null) return null;

    return RestMethod(
      name: name,
      verb: verb,
      route: relicRoute.path,
      params: params,
      scopes: _requiredScopes(method),
      successStatus: returnsVoid ? 204 : (name == 'create' ? 201 : 200),
      returnsVoid: returnsVoid,
      customResponse: customResponse,
      isStream: isStream,
      isSse: isSse,
      incomingTypeCode: incomingTypeCode,
      resultSchema: returnsVoid ? null : schemas.schemaFor(result),
      resultNullable: JsonSchemaBuilder.isNullable(result),
      incomingSchema: incomingType is InterfaceType
          ? schemas.schemaFor(incomingType.typeArguments.single)
          : null,
      docs: JsonSchemaBuilder.docs(method),
    );
  }

  /// The verb and path of each `@Get`/`@Post`/`@Put`/`@Patch`/`@Delete` on
  /// [method].
  Iterable<(HttpVerb, String)> _routeAnnotations(MethodElement method) sync* {
    for (final (name, value) in _restAnnotations(method)) {
      final verb = HttpVerb.values.where((v) => v.name == name.toLowerCase());
      if (verb.isEmpty) continue;
      yield (verb.single, _field(value, 'path')?.toStringValue() ?? '/');
    }
  }

  /// Scope names from the `@RequireScopes` annotations on [method].
  List<String?> _requiredScopes(MethodElement method) => [
    for (final (name, value) in _restAnnotations(method))
      if (name == 'RequireScopes')
        for (final scope in _field(value, 'scopes')?.toListValue() ?? const [])
          _field(scope, 'name')?.toStringValue(),
  ];

  /// The `serverpod_rest` annotations on [element], as (class name, value).
  Iterable<(String, DartObject)> _restAnnotations(Element element) sync* {
    for (final annotation in element.metadata.annotations) {
      final value = annotation.computeConstantValue();
      final type = value?.type;
      if (value == null || type is! InterfaceType) continue;
      if (!_isFromPackage(type.element, 'serverpod_rest')) continue;
      yield (type.element.name!, value);
    }
  }

  /// The Dart source for [type], or `null` when the generated file cannot
  /// name it. Records the imports the type needs in [typeImports].
  String? _typeCode(DartType type, _ResourceContext context) {
    if (type is! InterfaceType) return null;
    final element = type.element;
    var code = element.name!;
    if (element.library == context.library) {
      code = '${context.prefix}.$code';
    } else if (!element.library.isDartCore) {
      final uri = _importDeclaring(element, context);
      if (uri == null) return null;
      typeImports.add(uri);
    }
    if (type.typeArguments.isNotEmpty) {
      final arguments = [
        for (final argument in type.typeArguments) _typeCode(argument, context),
      ];
      if (arguments.contains(null)) return null;
      code = '$code<${arguments.join(', ')}>';
    }
    return _isNullable(type) ? '$code?' : code;
  }

  /// The unprefixed import of the resource library that provides [element],
  /// as a URI relative to the generated file.
  String? _importDeclaring(Element element, _ResourceContext context) {
    for (final fragment in context.library.fragments) {
      for (final import in fragment.libraryImports) {
        if (import.prefix != null) continue;
        if (import.namespace.get2(element.name!) != element) continue;
        final uri = import.uri;
        if (uri is! DirectiveUriWithRelativeUriString) continue;
        final text = uri.relativeUriString;
        if (Uri.parse(text).hasScheme) return text;
        return _importUriFor(
          p.normalize(p.join(p.dirname(context.file), text)),
        );
      }
    }
    return null;
  }

  /// The import URI of [absolutePath] relative to the generated file.
  String _importUriFor(String absolutePath) =>
      p.posix.joinAll(p.split(p.relative(absolutePath, from: outputDir)));
}

/// Reads a resource's `requireLogin` and `requiredScopes` getters when their
/// bodies are simple enough to evaluate statically (`=> true`,
/// `=> {SomeScopes.read}`). Not overridden means the defaults (`false`, no
/// scopes); overridden but not evaluable means `null` (unknown).
class _AccessGetters extends RecursiveAstVisitor<void> {
  /// The resource class whose getters are read.
  final ClassElement resourceClass;

  /// The `requireLogin` value, or `null` when it cannot be evaluated.
  bool? requireLogin = false;

  /// The `requiredScopes` names, or `null` when they cannot be evaluated.
  List<String?>? requiredScopes = const [];

  /// Creates a visitor for [resourceClass].
  _AccessGetters(this.resourceClass);

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final element = node.declaredFragment?.element;
    if (!node.isGetter || element?.enclosingElement != resourceClass) return;
    final name = node.name.lexeme;
    if (name == 'requireLogin') requireLogin = null;
    if (name == 'requiredScopes') requiredScopes = null;
    final body = node.body;
    if (body is! ExpressionFunctionBody) return;
    final expression = body.expression;
    switch (name) {
      case 'requireLogin' when expression is BooleanLiteral:
        requireLogin = expression.value;
      case 'requiredScopes' when expression is SetOrMapLiteral:
        final names = <String?>[];
        for (final item in expression.elements) {
          final scope = item is Identifier ? item.element : null;
          final value = scope is GetterElement
              ? scope.variable.computeConstantValue()
              : null;
          if (value == null) return;
          names.add(_field(value, 'name')?.toStringValue());
        }
        requiredScopes = names;
    }
  }
}

/// What [ResourceAnalyzer] needs to know about the file being analyzed.
class _ResourceContext {
  /// Absolute path of the resource file.
  final String file;

  /// The resource file's library.
  final LibraryElement library;

  /// The resource class name.
  final String className;

  /// The route segments from the file's location.
  final List<RouteSegment> segments;

  /// The prefix the generated file imports the resource file with.
  final String prefix;

  /// Creates the context for one resource file.
  _ResourceContext({
    required this.file,
    required this.library,
    required this.className,
    required this.segments,
    required this.prefix,
  });
}

/// The field [name] of a constant [object], looking through superclasses.
DartObject? _field(DartObject object, String name) {
  for (DartObject? current = object; current != null;) {
    final value = current.getField(name);
    if (value != null) return value;
    current = current.getField('(super)');
  }
  return null;
}

/// Whether [element] is declared in the package [package].
bool _isFromPackage(Element element, String package) {
  final uri = element.library?.uri;
  return uri != null &&
      uri.scheme == 'package' &&
      uri.pathSegments.first == package;
}

/// Whether [element] is a class extending `RestEndpoint`.
bool _isRestEndpoint(ClassElement element) => element.allSupertypes.any(
  (type) =>
      type.element.name == 'RestEndpoint' &&
      _isFromPackage(type.element, 'serverpod_rest'),
);

/// Routes (below `/api`) that `restDocsRoutes` in `serverpod_rest` serves
/// when `registerApiRoutes(pod, serveDocs: true)` is used.
const _reservedPaths = {'/docs', '/openapi.json'};

/// Whether [type] is Serverpod's `Session`.
bool _isSession(DartType type) =>
    type is InterfaceType &&
    type.element.name == 'Session' &&
    _isFromPackage(type.element, 'serverpod');

/// Whether [type] is Relic's `Request`, bound to the incoming request.
bool _isRequest(DartType type) =>
    type is InterfaceType &&
    type.element.name == 'Request' &&
    _isFromPackage(type.element, 'relic_core');

/// Whether [type] is `RestResponse<T>`, whose `T` is the method's result.
bool _isRestResponse(InterfaceType type) =>
    type.element.name == 'RestResponse' &&
    _isFromPackage(type.element, 'serverpod_rest');

/// Whether [type] ends in `?`.
bool _isNullable(DartType type) =>
    type.nullabilitySuffix == NullabilitySuffix.question;

/// Whether [type] can be read from a URL path segment or query parameter.
bool _isSimple(DartType type) {
  if (type is! InterfaceType) return false;
  final element = type.element;
  return type.isDartCoreString ||
      type.isDartCoreInt ||
      type.isDartCoreDouble ||
      type.isDartCoreBool ||
      element is EnumElement ||
      (element.name == 'DateTime' && element.library.isDartCore) ||
      (element.name == 'UuidValue' && _isFromPackage(element, 'uuid'));
}
