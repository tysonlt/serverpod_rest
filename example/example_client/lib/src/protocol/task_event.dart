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
import 'package:example_client/src/protocol/protocol.dart' as _io5vsmj2;
import 'package:serverpod_client/serverpod_client.dart' as _isc;
import 'protocol.dart' as _il2as5qe;
import 'task.dart' as _iwn6t6fs;

/// Live event sent when a task is created.
abstract class TaskEvent extends _il2as5qe.LiveEvent
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  TaskEvent._({
    required super.occurredAt,
    required this.task,
  });

  factory TaskEvent({
    required DateTime occurredAt,
    required _iwn6t6fs.Task task,
  }) = _TaskEventImpl;

  factory TaskEvent.fromJson(Map<String, dynamic> jsonSerialization) {
    return TaskEvent(
      occurredAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['occurredAt'],
      ),
      task: _io5vsmj2.Protocol().deserialize<_iwn6t6fs.Task>(
        jsonSerialization['task'],
      ),
    );
  }

  /// The created task.
  _iwn6t6fs.Task task;

  /// Returns a shallow copy of this [TaskEvent]
  /// with some or all fields replaced by the given arguments.
  @override
  @_isc.useResult
  TaskEvent copyWith({
    DateTime? occurredAt,
    _iwn6t6fs.Task? task,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'TaskEvent',
      'occurredAt': occurredAt.toJson(),
      'task': task.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'TaskEvent',
      'occurredAt': occurredAt.toJson(),
      'task': task.toJsonForProtocol(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _TaskEventImpl extends TaskEvent {
  _TaskEventImpl({
    required DateTime occurredAt,
    required _iwn6t6fs.Task task,
  }) : super._(
         occurredAt: occurredAt,
         task: task,
       );

  /// Returns a shallow copy of this [TaskEvent]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  TaskEvent copyWith({
    DateTime? occurredAt,
    _iwn6t6fs.Task? task,
  }) {
    return TaskEvent(
      occurredAt: occurredAt ?? this.occurredAt,
      task: task ?? this.task.copyWith(),
    );
  }
}
