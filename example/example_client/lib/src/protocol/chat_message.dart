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

/// A message in a chat room, sent and received over the chat WebSocket.
abstract class ChatMessage
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ChatMessage._({
    required this.text,
    this.sender,
  });

  factory ChatMessage({
    required String text,
    String? sender,
  }) = _ChatMessageImpl;

  factory ChatMessage.fromJson(Map<String, dynamic> jsonSerialization) {
    return ChatMessage(
      text: jsonSerialization['text'] as String,
      sender: jsonSerialization['sender'] as String?,
    );
  }

  /// The message text.
  String text;

  /// Who sent it; set by the server from the authenticated user.
  String? sender;

  /// Returns a shallow copy of this [ChatMessage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ChatMessage copyWith({
    String? text,
    String? sender,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ChatMessage',
      'text': text,
      if (sender != null) 'sender': sender,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ChatMessage',
      'text': text,
      if (sender != null) 'sender': sender,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _ChatMessageImpl extends ChatMessage {
  _ChatMessageImpl({
    required String text,
    String? sender,
  }) : super._(
         text: text,
         sender: sender,
       );

  /// Returns a shallow copy of this [ChatMessage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ChatMessage copyWith({
    String? text,
    Object? sender = _Undefined,
  }) {
    return ChatMessage(
      text: text ?? this.text,
      sender: sender is String? ? sender : this.sender,
    );
  }
}
