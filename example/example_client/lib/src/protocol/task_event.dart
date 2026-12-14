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
import 'task.dart' as _iwn6t6fs;

/// Live event sent when a task is created.
abstract class TaskEvent
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  TaskEvent._({required this.task});

  factory TaskEvent({required _iwn6t6fs.Task task}) = _TaskEventImpl;

  factory TaskEvent.fromJson(Map<String, dynamic> jsonSerialization) {
    return TaskEvent(
      task: _io5vsmj2.Protocol().deserialize<_iwn6t6fs.Task>(
        jsonSerialization['task'],
      ),
    );
  }

  /// The created task.
  _iwn6t6fs.Task task;

  /// Returns a shallow copy of this [TaskEvent]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  TaskEvent copyWith({_iwn6t6fs.Task? task});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'TaskEvent',
      'task': task.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'TaskEvent',
      'task': task.toJsonForProtocol(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _TaskEventImpl extends TaskEvent {
  _TaskEventImpl({required _iwn6t6fs.Task task}) : super._(task: task);

  /// Returns a shallow copy of this [TaskEvent]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  TaskEvent copyWith({_iwn6t6fs.Task? task}) {
    return TaskEvent(task: task ?? this.task.copyWith());
  }
}
