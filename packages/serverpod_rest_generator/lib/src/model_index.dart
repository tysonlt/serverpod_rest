import 'package:serverpod_cli/analyzer.dart';
// serverpod_cli does not export these. ModelSource and ModelHelper are how
// `serverpod generate` finds the project's and its modules' model files, and
// GeneratorConfig.load reads the command line's experimental features.
// ignore: implementation_imports
import 'package:serverpod_cli/src/config/experimental_feature.dart';
// ignore: implementation_imports
import 'package:serverpod_cli/src/util/model_helper.dart';

/// The Serverpod models of a server package and its modules, by class name,
/// as `serverpod generate` reads them.
///
/// The Dart classes generated from them carry the field types; this index
/// adds what the types do not: field scopes, defaults, JSON keys, inherited
/// fields and how enums are serialized.
class ModelIndex {
  /// Definitions by class or enum name. A project model wins over a module
  /// model of the same name.
  final Map<String, SerializableModelDefinition> models;

  /// Creates an index from [models].
  const ModelIndex(this.models);

  /// Reads the models of the Serverpod server package in [serverDir], with
  /// Serverpod's own model analyzer, including those of its modules.
  ///
  /// Throws when [serverDir] is not a Serverpod server package.
  static Future<ModelIndex> load(String serverDir) async {
    CommandLineExperimentalFeatures.initialize(const []);
    final config = await GeneratorConfig.load(
      serverRootDir: serverDir,
      interactive: false,
    );
    final sources = await ModelHelper.loadProjectYamlModelsFromDisk(config);
    final definitions = [
      for (final source in sources)
        ?SerializableModelAnalyzer.extractModelDefinition(source, config),
    ];
    SerializableModelAnalyzer.resolveModelDependencies(definitions);
    final models = <String, SerializableModelDefinition>{};
    for (final projectFirst in [true, false]) {
      for (final model in definitions) {
        if ((model.type.moduleAlias == defaultModuleAlias) == projectFirst) {
          models.putIfAbsent(model.className, () => model);
        }
      }
    }
    return ModelIndex(models);
  }

  /// The definition named [name], if the package or a module declares one.
  SerializableModelDefinition? operator [](String name) => models[name];
}
