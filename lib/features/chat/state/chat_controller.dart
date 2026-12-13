import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/models/message.dart';
import '../../../core/models/profile.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_helpers.dart';
import '../data/chat_repository.dart';

/// Work area E (see ARCHITECTURE.md section 9).
///
/// Chat screen state: the live list of messages, sender names, and sending.
class ChatController extends ChangeNotifier {
  ChatController({
    required this._repository,
    required this.projectId,
    required this.userId,
  });

  final ChatRepository _repository;
  final String projectId;
  final String? userId;

  bool isLoading = true;
  String? error;
  List<Message> messages = [];
  Map<String, Profile> _profiles = {};

  bool isSending = false;
  String? sendError;

  StreamSubscription<List<Message>>? _subscription;
  bool _reloadingNames = false;
  bool _disposed = false;

  bool isMine(Message message) => message.senderId == userId;

  String senderName(Message message) => displayName(
        userId: message.senderId,
        profile: _profiles[message.senderId],
      );

  /// Loads names, then listens for messages.
  Future<void> start() async {
    isLoading = true;
    error = null;
    _notify();
    await _subscription?.cancel();
    try {
      _profiles = await _repository.fetchMemberProfiles(projectId);
    } catch (e) {
      error = "Couldn't open the chat. ${friendlyError(e)}";
      isLoading = false;
      _notify();
      return;
    }
    _subscription = _repository.watchMessages(projectId).listen(
      (list) {
        messages = list;
        isLoading = false;
        _notify();
        _reloadNamesIfNeeded();
      },
      onError: (Object e) {
        error = "The chat lost its connection. ${friendlyError(e)}";
        isLoading = false;
        _notify();
      },
    );
  }

  /// Someone who joined after the chat opened: load names again, once.
  Future<void> _reloadNamesIfNeeded() async {
    final unknown = messages.any(
      (m) => m.senderId != null && !_profiles.containsKey(m.senderId),
    );
    if (!unknown || _reloadingNames) return;
    _reloadingNames = true;
    try {
      _profiles = await _repository.fetchMemberProfiles(projectId);
      _notify();
    } catch (_) {
      // Names stay "Former member" until the chat is opened again.
    }
  }

  /// Sends [text]. Returns true on success, so the screen can clear the box.
  Future<bool> send(String text) async {
    if (text.trim().isEmpty || isSending) return false;
    isSending = true;
    sendError = null;
    _notify();
    try {
      await _repository.sendMessage(projectId: projectId, content: text);
      isSending = false;
      _notify();
      return true;
    } catch (e) {
      sendError = "Message not sent. ${friendlyError(e)}";
      isSending = false;
      _notify();
      return false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
