import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/services/supabase_service.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/chat_repository.dart';
import '../state/chat_controller.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_input.dart';

/// Work area E (see ARCHITECTURE.md section 9).
///
/// Group chat for one project (Supabase Realtime).
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.projectId, this.repository});

  final String projectId;

  /// Tests pass a fake; the app uses the real repository.
  final ChatRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return ChatController(
          repository: repository ?? ChatRepository(supabase.client),
          projectId: projectId,
          userId: supabase.currentUserId,
        )..start();
      },
      child: const _ChatView(),
    );
  }
}

class _ChatView extends StatelessWidget {
  const _ChatView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChatController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Group chat')),
      body: Column(
        children: [
          Expanded(child: _messages(controller)),
          if (controller.sendError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                controller.sendError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (controller.error == null)
            MessageInput(
              onSend: controller.send,
              isSending: controller.isSending,
            ),
        ],
      ),
    );
  }

  Widget _messages(ChatController controller) {
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.start);
    }
    if (controller.isLoading) return const LoadingView();
    if (controller.messages.isEmpty) {
      return const EmptyView(
        message: 'No messages yet. Say hello to your team!',
        icon: Icons.chat_bubble_outline,
      );
    }
    // Reversed, so the newest message sits at the bottom and new ones
    // appear there without scrolling by hand.
    final newestFirst = controller.messages.reversed.toList();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(12),
      itemCount: newestFirst.length,
      itemBuilder: (context, index) {
        final message = newestFirst[index];
        return MessageBubble(
          key: ValueKey(message.id),
          message: message,
          senderName: controller.senderName(message),
          isMine: controller.isMine(message),
        );
      },
    );
  }
}
