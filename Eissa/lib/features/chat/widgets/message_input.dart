import 'package:material_ui/material_ui.dart';

import '../../../core/utils/validators.dart';

/// Work area E (see ARCHITECTURE.md section 9).
///
/// The text box and send button at the bottom of the chat. The text is only
/// cleared when [onSend] reports that the message was sent.
class MessageInput extends StatefulWidget {
  const MessageInput({super.key, required this.onSend, this.isSending = false});

  /// Returns true when the message was sent.
  final Future<bool> Function(String text) onSend;
  final bool isSending;

  @override
  State<MessageInput> createState() => _MessageInputState();
}

class _MessageInputState extends State<MessageInput> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final problem = Validators.message(_text.text);
    if (problem != null) {
      // An empty box: just do nothing. Too long: say so.
      setState(() => _error = _text.text.trim().isEmpty ? null : problem);
      return;
    }
    setState(() => _error = null);
    if (await widget.onSend(_text.text) && mounted) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Message',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'Send',
              onPressed: widget.isSending ? null : _send,
              icon: widget.isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}
