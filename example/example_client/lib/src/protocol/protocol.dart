/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member
// ignore_for_file: dead_code, unnecessary_type_check

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:serverpod_client/serverpod_client.dart' as _isc;
import 'chat_message.dart' as _ivuncx2e;
import 'greetings/greeting.dart' as _izw8z7ou;
import 'live_event.dart' as _i47x1vkc;
import 'project.dart' as _ifiazq2p;
import 'project_archived_exception.dart' as _isx8jlxc;
import 'task.dart' as _iwn6t6fs;
import 'task_event.dart' as _io0tje1k;
import 'task_priority.dart' as _ifg2vma4;
export 'chat_message.dart';
export 'greetings/greeting.dart';
export 'task_event.dart';
export 'live_event.dart';
export 'project.dart';
export 'project_archived_exception.dart';
export 'task.dart';
export 'task_priority.dart';
export 'client.dart';

class Protocol extends _isc.SerializationManager
    implements _isc.ProtocolDeserializationProvider {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

  @override
  _isc.ProtocolDeserialization get deserializationMetadata =>
      _isc.ProtocolDeserialization.cached(
        this,
        types: const [
          _isc.getType<_ivuncx2e.ChatMessage>,
          _isc.getType<_izw8z7ou.Greeting>,
          _isc.getType<_io0tje1k.TaskEvent>,
          _isc.getType<_i47x1vkc.LiveEvent>,
          _isc.getType<_ifiazq2p.Project>,
          _isc.getType<_isx8jlxc.ProjectArchivedException>,
          _isc.getType<_iwn6t6fs.Task>,
          _isc.getType<_ifg2vma4.TaskPriority>,
          _isc.getType<_ivuncx2e.ChatMessage?>,
          _isc.getType<_izw8z7ou.Greeting?>,
          _isc.getType<_io0tje1k.TaskEvent?>,
          _isc.getType<_i47x1vkc.LiveEvent?>,
          _isc.getType<_ifiazq2p.Project?>,
          _isc.getType<_isx8jlxc.ProjectArchivedException?>,
          _isc.getType<_iwn6t6fs.Task?>,
          _isc.getType<_ifg2vma4.TaskPriority?>,
        ],
        modules: const [],
        classNames: const [
          'ChatMessage',
          'Greeting',
          'TaskEvent',
          'LiveEvent',
          'Project',
          'ProjectArchivedException',
          'Task',
          'TaskPriority',
        ],
      );

  static String? getClassNameFromObjectJson(dynamic data) =>
      _isc.ProtocolDeserialization.readClassName(data);

  @override
  T deserialize<T>(
    dynamic data, [
    Type? t,
  ]) {
    t ??= T;
    final rawDataClassName = _isc.ProtocolDeserialization.readClassName(data);
    final dataClassName = rawDataClassName;
    if (dataClassName != null && dataClassName != getClassNameForType(t)) {
      try {
        return deserializeByClassName({
          'className': dataClassName,
          'data': data,
        });
      } on _isc.DeserializationClassNameNotFoundException catch (_) {
        // If the className is not recognized (e.g., older client receiving
        // data with a new subtype), fall back to deserializing without the
        // className, using the expected type T.
      }
    }

    if (t == _ivuncx2e.ChatMessage) {
      return _ivuncx2e.ChatMessage.fromJson(data) as T;
    }
    if (t == _izw8z7ou.Greeting) {
      return _izw8z7ou.Greeting.fromJson(data) as T;
    }
    if (t == _io0tje1k.TaskEvent) {
      return _io0tje1k.TaskEvent.fromJson(data) as T;
    }
    if (t == _i47x1vkc.LiveEvent) {
      return _i47x1vkc.LiveEvent.fromJson(data) as T;
    }
    if (t == _ifiazq2p.Project) {
      return _ifiazq2p.Project.fromJson(data) as T;
    }
    if (t == _isx8jlxc.ProjectArchivedException) {
      return _isx8jlxc.ProjectArchivedException.fromJson(data) as T;
    }
    if (t == _iwn6t6fs.Task) {
      return _iwn6t6fs.Task.fromJson(data) as T;
    }
    if (t == _ifg2vma4.TaskPriority) {
      return _ifg2vma4.TaskPriority.fromJson(data) as T;
    }
    if (t == _isc.getType<_ivuncx2e.ChatMessage?>()) {
      return (data != null ? _ivuncx2e.ChatMessage.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_izw8z7ou.Greeting?>()) {
      return (data != null ? _izw8z7ou.Greeting.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_io0tje1k.TaskEvent?>()) {
      return (data != null ? _io0tje1k.TaskEvent.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_i47x1vkc.LiveEvent?>()) {
      return (data != null ? _i47x1vkc.LiveEvent.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_ifiazq2p.Project?>()) {
      return (data != null ? _ifiazq2p.Project.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_isx8jlxc.ProjectArchivedException?>()) {
      return (data != null
              ? _isx8jlxc.ProjectArchivedException.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_iwn6t6fs.Task?>()) {
      return (data != null ? _iwn6t6fs.Task.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_ifg2vma4.TaskPriority?>()) {
      return (data != null ? _ifg2vma4.TaskPriority.fromJson(data) : null) as T;
    }
    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _ivuncx2e.ChatMessage => 'ChatMessage',
      _izw8z7ou.Greeting => 'Greeting',
      _io0tje1k.TaskEvent => 'TaskEvent',
      _i47x1vkc.LiveEvent => 'LiveEvent',
      _ifiazq2p.Project => 'Project',
      _isx8jlxc.ProjectArchivedException => 'ProjectArchivedException',
      _iwn6t6fs.Task => 'Task',
      _ifg2vma4.TaskPriority => 'TaskPriority',
      _ => null,
    };
  }

  @override
  String? getClassNameForObject(Object? data) {
    String? className = super.getClassNameForObject(data);
    if (className != null) return className;

    if (data is Map<String, dynamic> && data['__className__'] is String) {
      return (data['__className__'] as String).replaceFirst('example.', '');
    }

    switch (data) {
      case _ivuncx2e.ChatMessage():
        return 'ChatMessage';
      case _izw8z7ou.Greeting():
        return 'Greeting';
      case _io0tje1k.TaskEvent():
        return 'TaskEvent';
      case _i47x1vkc.LiveEvent():
        return 'LiveEvent';
      case _ifiazq2p.Project():
        return 'Project';
      case _isx8jlxc.ProjectArchivedException():
        return 'ProjectArchivedException';
      case _iwn6t6fs.Task():
        return 'Task';
      case _ifg2vma4.TaskPriority():
        return 'TaskPriority';
    }
    return null;
  }

  @override
  dynamic deserializeByClassName(Map<String, dynamic> data) {
    var dataClassName = data['className'];
    if (dataClassName is! String) {
      return super.deserializeByClassName(data);
    }
    if (dataClassName == 'ChatMessage') {
      return deserialize<_ivuncx2e.ChatMessage>(data['data']);
    }
    if (dataClassName == 'Greeting') {
      return deserialize<_izw8z7ou.Greeting>(data['data']);
    }
    if (dataClassName == 'TaskEvent') {
      return deserialize<_io0tje1k.TaskEvent>(data['data']);
    }
    if (dataClassName == 'LiveEvent') {
      return deserialize<_i47x1vkc.LiveEvent>(data['data']);
    }
    if (dataClassName == 'Project') {
      return deserialize<_ifiazq2p.Project>(data['data']);
    }
    if (dataClassName == 'ProjectArchivedException') {
      return deserialize<_isx8jlxc.ProjectArchivedException>(data['data']);
    }
    if (dataClassName == 'Task') {
      return deserialize<_iwn6t6fs.Task>(data['data']);
    }
    if (dataClassName == 'TaskPriority') {
      return deserialize<_ifg2vma4.TaskPriority>(data['data']);
    }
    return super.deserializeByClassName(data);
  }

  @override
  String getModuleName() => 'example';

  /// Maps any `Record`s known to this [Protocol] to their JSON representation
  ///
  /// Throws in case the record type is not known.
  ///
  /// This method will return `null` (only) for `null` inputs.
  Map<String, dynamic>? mapRecordToJson(Record? record) {
    if (record == null) {
      return null;
    }
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
