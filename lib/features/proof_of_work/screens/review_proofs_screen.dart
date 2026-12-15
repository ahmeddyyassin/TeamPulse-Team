import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/services/storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/proof_repository.dart';
import '../state/proof_review_controller.dart';
import '../widgets/proof_card.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Proofs waiting for review in one project (leaders): approve, or reject
/// with a reason.
class ReviewProofsScreen extends StatelessWidget {
  const ReviewProofsScreen({
    super.key,
    required this.projectId,
    this.repository,
  });

  final String projectId;

  /// Tests pass a fake; the app uses the real repository.
  final ProofRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return ProofReviewController(
          repository: repository ??
              ProofRepository(supabase.client, context.read<StorageService>()),
          projectId: projectId,
          userId: supabase.currentUserId,
        )..load();
      },
      child: const _ReviewProofsView(),
    );
  }
}

class _ReviewProofsView extends StatelessWidget {
  const _ReviewProofsView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProofReviewController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Review proofs')),
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, ProofReviewController controller) {
    if (controller.isLoading && controller.proofs.isEmpty) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    if (!controller.isLeader) {
      return const EmptyView(
        message: 'Only project leaders can review proofs.',
        icon: Icons.lock_outline,
      );
    }
    return RefreshIndicator(
      onRefresh: controller.load,
      child: controller.proofs.isEmpty
          // A scrollable list, so pull-to-refresh still works when empty.
          ? ListView(
              children: const [
                SizedBox(height: 120),
                EmptyView(
                  message: 'No proofs are waiting for review.',
                  icon: Icons.task_alt,
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: controller.proofs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) =>
                  _proofItem(context, controller, controller.proofs[index]),
            ),
    );
  }

  Widget _proofItem(
    BuildContext context,
    ProofReviewController controller,
    ProjectProof item,
  ) {
    final busy = controller.busyIds.contains(item.proof.id);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ProofCard(
          key: ValueKey(item.proof.id),
          proof: item.proof,
          taskTitle: item.taskTitle,
          submitterName: item.submitterName,
          loadImageUrl: controller.imageUrl,
          actions: [
            OutlinedButton(
              onPressed: busy ? null : () => _reject(context, controller, item),
              child: const Text('Reject'),
            ),
            FilledButton(
              onPressed:
                  busy ? null : () => _approve(context, controller, item),
              child: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Approve'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _approve(
    BuildContext context,
    ProofReviewController controller,
    ProjectProof item,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final problem = await controller.approve(item);
    messenger.showSnackBar(SnackBar(
      content: Text(problem ?? '"${item.taskTitle}" approved: the task is done.'),
    ));
  }

  Future<void> _reject(
    BuildContext context,
    ProofReviewController controller,
    ProjectProof item,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => RejectProofDialog(taskTitle: item.taskTitle),
    );
    if (note == null) return; // cancelled
    final problem = await controller.reject(item, note);
    messenger.showSnackBar(SnackBar(
      content: Text(
          problem ?? '"${item.taskTitle}" rejected: it is back in progress.'),
    ));
  }
}

/// Asks why a proof is rejected. Returns the reason, or null if cancelled.
class RejectProofDialog extends StatefulWidget {
  const RejectProofDialog({super.key, required this.taskTitle});

  final String taskTitle;

  @override
  State<RejectProofDialog> createState() => _RejectProofDialogState();
}

class _RejectProofDialogState extends State<RejectProofDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _reason.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Reject "${widget.taskTitle}"?'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _reason,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason',
            hintText: 'What should be done again?',
          ),
          validator: Validators.reviewNote,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('Reject')),
      ],
    );
  }
}
