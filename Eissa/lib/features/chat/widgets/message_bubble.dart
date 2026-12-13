import 'package:material_ui/material_ui.dart';

import '../../../core/models/message.dart';
import '../../../core/utils/date_formatter.dart';

/// Work area E (see ARCHITECTURE.md section 9).
///
/// One chat message. The user's own messages are on the right in the
/// primary colour; others are on the left with the sender's name.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.senderName,
    required this.isMine,
  });

  final Message message;
  final String senderName;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background =
        isMine ? colors.primaryContainer : colors.surfaceContainerHighest;
    final foreground =
        isMine ? colors.onPrimaryContainer : colors.onSurface;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isMine)
                Text(
                  senderName,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              Text(message.content, style: TextStyle(color: foreground)),
              const SizedBox(height: 2),
              Text(
                DateFormatter.time(message.createdAt),
                style: TextStyle(
                  color: foreground.withValues(alpha: 0.7),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
