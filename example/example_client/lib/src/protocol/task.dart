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
import 'task_priority.dart' as _ifg2vma4;

/// A task belonging to a project.
abstract class Task
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  Task._({
    this.id,
    required this.projectId,
    required this.title,
    _ifg2vma4.TaskPriority? priority,
    this.dueAt,
  }) : priority = priority ?? _ifg2vma4.TaskPriority.normal;

  factory Task({
    _isc.UuidValue? id,
    required _isc.UuidValue projectId,
    required String title,
    _ifg2vma4.TaskPriority? priority,
    DateTime? dueAt,
  }) = _TaskImpl;

  factory Task.fromJson(Map<String, dynamic> jsonSerialization) {
    return Task(
      id: jsonSerialization['id'] == null
          ? null
          : _isc.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      projectId: _isc.UuidValueJsonExtension.fromJson(
        jsonSerialization['projectId'],
      ),
      title: jsonSerialization['title'] as String,
      priority: jsonSerialization['priority'] == null
          ? null
          : _ifg2vma4.TaskPriority.fromJson(
              (jsonSerialization['priority'] as String),
            ),
      dueAt: jsonSerialization['dueAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['dueAt']),
    );
  }

  /// The database id, set if the object has been inserted into the
  /// database or if it has been fetched from the database. Otherwise,
  /// the id will be null.
  _isc.UuidValue? id;

  /// Owning project.
  _isc.UuidValue projectId;

  /// Task title.
  String title;

  /// Priority of the task.
  _ifg2vma4.TaskPriority priority;

  /// Optional due date.
  DateTime? dueAt;

  /// Returns a shallow copy of this [Task]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  Task copyWith({
    _isc.UuidValue? id = const _isc.$UndefinedUuidValue(),
    _isc.UuidValue? projectId,
    String? title,
    _ifg2vma4.TaskPriority? priority,
    DateTime? dueAt = const _isc.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'Task',
      if (id != null) 'id': id?.toJson(),
      'projectId': projectId.toJson(),
      'title': title,
      'priority': priority.toJson(),
      if (dueAt != null) 'dueAt': dueAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'Task',
      if (id != null) 'id': id?.toJson(),
      'projectId': projectId.toJson(),
      'title': title,
      'priority': priority.toJson(),
      if (dueAt != null) 'dueAt': dueAt?.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _TaskImpl extends Task {
  _TaskImpl({
    _isc.UuidValue? id,
    required _isc.UuidValue projectId,
    required String title,
    _ifg2vma4.TaskPriority? priority,
    DateTime? dueAt,
  }) : super._(
         id: id,
         projectId: projectId,
         title: title,
         priority: priority,
         dueAt: dueAt,
       );

  /// Returns a shallow copy of this [Task]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  Task copyWith({
    _isc.UuidValue? id = const _isc.$UndefinedUuidValue(),
    _isc.UuidValue? projectId,
    String? title,
    _ifg2vma4.TaskPriority? priority,
    DateTime? dueAt = const _isc.$UndefinedDateTime(),
  }) {
    return Task(
      id: id is _isc.UndefinedSentinel ? this.id : id,
      projectId: projectId ?? this.projectId,
      title: title ?? this.title,
      priority: priority ?? this.priority,
      dueAt: dueAt is _isc.UndefinedSentinel ? this.dueAt : dueAt,
    );
  }
}
