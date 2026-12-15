import 'package:serverpod/serverpod.dart';
import 'package:serverpod_rest/serverpod_rest.dart';

import '../../auth/test_auth.dart';
import '../../generated/protocol.dart';

/// Chat rooms over a WebSocket, served at `/api/v1/chat/join?room=…`.
///
/// The client's first message authenticates (`{"token": "writer"}`); each
/// later message is a [ChatMessage] posted to the room, and every message in
/// the room (including the client's own) is sent back.
class ChatRest extends RestEndpoint {
  @override
  bool get requireLogin => true;

  @override
  Set<Scope> get requiredScopes => {ExampleScopes.read};

  /// `GET /api/v1/chat/join?room=…` (WebSocket) — joins [room].
  Stream<ChatMessage> join(
    Session session,
    Stream<ChatMessage> incoming, {
    required String room,
  }) {
    final channel = 'chat-$room';
    final sender = session.authenticated?.userIdentifier;
    incoming.listen(
      (message) => session.messages.postMessage(
        channel,
        message.copyWith(sender: sender, sentAt: DateTime.now()),
      ),
    );
    return session.messages.createStream<ChatMessage>(channel);
  }
}
