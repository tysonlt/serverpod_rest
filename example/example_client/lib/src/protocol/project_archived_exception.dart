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
import 'package:serverpod_client/serverpod_client.dart' as _isc;

/// Thrown when changing a project that has been archived.
abstract class ProjectArchivedException
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  ProjectArchivedException._({required this.projectId});

  factory ProjectArchivedException({required _isc.UuidValue projectId}) =
      _ProjectArchivedExceptionImpl;

  factory ProjectArchivedException.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return ProjectArchivedException(
      projectId: _isc.UuidValueJsonExtension.fromJson(
        jsonSerialization['projectId'],
      ),
    );
  }

  /// The archived project.
  _isc.UuidValue projectId;

  /// Returns a shallow copy of this [ProjectArchivedException]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ProjectArchivedException copyWith({_isc.UuidValue? projectId});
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
  _ProjectArchivedExceptionImpl({required _isc.UuidValue projectId})
    : super._(projectId: projectId);

  /// Returns a shallow copy of this [ProjectArchivedException]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ProjectArchivedException copyWith({_isc.UuidValue? projectId}) {
    return ProjectArchivedException(projectId: projectId ?? this.projectId);
  }
}
