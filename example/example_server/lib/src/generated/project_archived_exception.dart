/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:serverpod/serverpod.dart' as _is;

/// Thrown when changing a project that has been archived.
abstract class ProjectArchivedException
    implements
        _is.SerializableException,
        _is.SerializableModel,
        _is.ProtocolSerialization {
  ProjectArchivedException._({required this.projectId});

  factory ProjectArchivedException({required _is.UuidValue projectId}) =
      _ProjectArchivedExceptionImpl;

  factory ProjectArchivedException.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return ProjectArchivedException(
      projectId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['projectId'],
      ),
    );
  }

  /// The archived project.
  _is.UuidValue projectId;

  /// Returns a shallow copy of this [ProjectArchivedException]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  ProjectArchivedException copyWith({_is.UuidValue? projectId});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ProjectArchivedException',
      'projectId': projectId.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ProjectArchivedException',
      'projectId': projectId.toJson(),
    };
  }

  @override
  String toString() {
    return 'ProjectArchivedException(projectId: $projectId)';
  }
}

class _ProjectArchivedExceptionImpl extends ProjectArchivedException {
  _ProjectArchivedExceptionImpl({required _is.UuidValue projectId})
    : super._(projectId: projectId);

  /// Returns a shallow copy of this [ProjectArchivedException]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  ProjectArchivedException copyWith({_is.UuidValue? projectId}) {
    return ProjectArchivedException(projectId: projectId ?? this.projectId);
  }
}
