import 'package:material_ui/material_ui.dart';

import '../../../core/models/proof_of_work.dart';
import '../../../core/utils/date_formatter.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// One proof of work: the photo, who sent it and when, where it was taken,
/// the note, the review result, and optional buttons ([actions]).
class ProofCard extends StatefulWidget {
  const ProofCard({
    super.key,
    required this.proof,
    required this.loadImageUrl,
    this.taskTitle,
    this.submitterName,
    this.actions = const [],
  });

  final ProofOfWork proof;

  /// Gets a short-lived link to the photo (the bucket is private).
  final Future<String> Function(String imagePath) loadImageUrl;

  final String? taskTitle;
  final String? submitterName;
  final List<Widget> actions;

  @override
  State<ProofCard> createState() => _ProofCardState();
}

class _ProofCardState extends State<ProofCard> {
  // Asked for once, not on every rebuild.
  late Future<String> _imageUrl = widget.loadImageUrl(widget.proof.imagePath);

  void _retryImage() {
    setState(() => _imageUrl = widget.loadImageUrl(widget.proof.imagePath));
  }

  @override
  Widget build(BuildContext context) {
    final proof = widget.proof;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColor = switch (proof.status) {
      ProofStatus.pending => colors.tertiary,
      ProofStatus.approved => colors.primary,
      ProofStatus.rejected => colors.error,
    };
    final by = widget.submitterName == null ? '' : '${widget.submitterName} · ';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: _ProofPhoto(imageUrl: _imageUrl, onRetry: _retryImage),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.taskTitle != null)
                  Text(widget.taskTitle!, style: theme.textTheme.titleMedium),
                Text(
                  '$by${DateFormatter.dateTime(proof.capturedAt)}',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.place_outlined,
                        size: 16, color: colors.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      '${proof.latitude.toStringAsFixed(5)}, '
                      '${proof.longitude.toStringAsFixed(5)}',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  proof.status.label,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (proof.note != null) ...[
                  const SizedBox(height: 4),
                  Text('Note: ${proof.note}'),
                ],
                if (proof.reviewNote != null) ...[
                  const SizedBox(height: 4),
                  Text('Review: ${proof.reviewNote}'),
                ],
                if (widget.actions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: widget.actions,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The photo, with a spinner while it loads and a retry button if it fails.
class _ProofPhoto extends StatelessWidget {
  const _ProofPhoto({required this.imageUrl, required this.onRetry});

  final Future<String> imageUrl;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget failed() => ColoredBox(
          color: colors.surfaceContainerHighest,
          child: Center(
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.broken_image_outlined),
              label: const Text("Couldn't load the photo. Try again"),
            ),
          ),
        );

    return FutureBuilder<String>(
      future: imageUrl,
      builder: (context, snapshot) {
        if (snapshot.hasError) return failed();
        if (!snapshot.hasData) {
          return ColoredBox(
            color: colors.surfaceContainerHighest,
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        return Image.network(
          snapshot.data!,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : const Center(child: CircularProgressIndicator()),
          errorBuilder: (context, error, stack) => failed(),
        );
      },
    );
  }
}
