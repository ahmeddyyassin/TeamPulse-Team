import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/deadline_badge.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/proof_repository.dart';
import '../state/proof_controller.dart';
import '../widgets/proof_card.dart';

/// Takes a photo and returns its bytes, or null if the user cancelled.
typedef PhotoTaker = Future<Uint8List?> Function();

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Submit proof for one task: take a photo, read the GPS position, upload
/// the photo, then call `submit_proof`. If the user's proof is already
/// waiting for review, it is shown here with a "Withdraw" button instead.
class SubmitProofScreen extends StatelessWidget {
  const SubmitProofScreen({
    super.key,
    required this.taskId,
    this.repository,
    this.takePhoto,
  });

  final String taskId;

  /// Tests pass fakes; the app uses the real repository and camera.
  final ProofRepository? repository;
  final PhotoTaker? takePhoto;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return ProofController(
          repository: repository ??
              ProofRepository(supabase.client, context.read<StorageService>()),
          location: context.read<LocationService>(),
          taskId: taskId,
          userId: supabase.currentUserId,
        )..load();
      },
      child: _SubmitProofView(takePhoto: takePhoto ?? _takePhotoWithCamera),
    );
  }

  /// Opens the camera. The photo is made smaller so it stays well under the
  /// 5 MB limit.
  static Future<Uint8List?> _takePhotoWithCamera() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    return file?.readAsBytes();
  }
}

class _SubmitProofView extends StatefulWidget {
  const _SubmitProofView({required this.takePhoto});

  final PhotoTaker takePhoto;

  @override
  State<_SubmitProofView> createState() => _SubmitProofViewState();
}

class _SubmitProofViewState extends State<_SubmitProofView> {
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _takePhoto() async {
    final controller = context.read<ProofController>();
    Uint8List? bytes;
    try {
      bytes = await widget.takePhoto();
    } catch (_) {
      if (mounted) {
        _showMessage("Couldn't open the camera. Allow TeamPulse to use the "
            'camera and try again.');
      }
      return;
    }
    if (bytes == null) return; // cancelled
    await controller.setPhoto(bytes);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final controller = context.read<ProofController>();
    final sent = await controller.submit(note: _note.text);
    if (!sent || !mounted) return;
    _showMessage('Proof submitted for review.');
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.taskDetail(controller.taskId));
    }
  }

  Future<void> _withdraw() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw proof?'),
        content: const Text(
            'Your proof is removed and the task goes back to "In progress", '
            'so you can submit a new one.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final controller = context.read<ProofController>();
    if (await controller.withdraw() && mounted) {
      _note.clear();
      _showMessage('Proof withdrawn.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProofController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Submit proof')),
      body: _body(controller),
    );
  }

  Widget _body(ProofController controller) {
    if (controller.isLoading && controller.task == null) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    if (controller.task == null) return const LoadingView();
    if (controller.canWithdraw) return _pendingProof(controller);
    final blocked = controller.blockedReason;
    if (blocked != null) {
      return EmptyView(message: blocked, icon: Icons.lock_outline);
    }
    return _form(controller);
  }

  /// Centred and at most 600 pixels wide, so it reads well on tablets.
  Widget _page(List<Widget> children) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget _taskHeader(ProofController controller) {
    final task = controller.task!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(task.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        DeadlineBadge(task: task),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _errorText(String? text) {
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }

  Widget _pendingProof(ProofController controller) {
    return _page([
      _taskHeader(controller),
      const Text('Your proof is waiting for a leader to review it.'),
      const SizedBox(height: 12),
      ProofCard(
        proof: controller.pendingProof!,
        loadImageUrl: controller.imageUrl,
      ),
      _errorText(controller.sendError),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: controller.isSending ? null : _withdraw,
        icon: const Icon(Icons.undo),
        label: const Text('Withdraw proof'),
      ),
    ]);
  }

  Widget _form(ProofController controller) {
    final colors = Theme.of(context).colorScheme;
    final photo = controller.photo;

    return _page([
      _taskHeader(controller),
      // 1. Photo
      if (photo == null)
        AspectRatio(
          aspectRatio: 4 / 3,
          child: Card(
            color: colors.surfaceContainerHighest,
            child: Center(
              child: FilledButton.tonalIcon(
                onPressed: controller.isSending ? null : _takePhoto,
                icon: const Icon(Icons.photo_camera),
                label: const Text('Take photo'),
              ),
            ),
          ),
        )
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Image.memory(photo, fit: BoxFit.cover),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: controller.isSending ? null : _takePhoto,
            icon: const Icon(Icons.refresh),
            label: const Text('Retake photo'),
          ),
        ),
      ],
      const SizedBox(height: 8),
      // 2. Location
      _location(controller),
      const SizedBox(height: 16),
      // 3. Note and send
      Form(
        key: _formKey,
        child: AppTextField(
          controller: _note,
          label: 'Note (optional)',
          validator: Validators.proofNote,
          maxLines: 3,
        ),
      ),
      _errorText(controller.sendError),
      const SizedBox(height: 16),
      AppButton(
        label: 'Submit proof',
        isLoading: controller.isSending,
        onPressed: controller.readyToSend ? _submit : null,
      ),
    ]);
  }

  Widget _location(ProofController controller) {
    final colors = Theme.of(context).colorScheme;
    if (controller.isLocating) {
      return const ListTile(
        contentPadding: EdgeInsets.zero,
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Getting your location…'),
      );
    }
    if (controller.hasLocation) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.place, color: colors.primary),
        title: const Text('Location added'),
        subtitle: Text('${controller.latitude!.toStringAsFixed(5)}, '
            '${controller.longitude!.toStringAsFixed(5)}'),
      );
    }
    if (controller.locationFailed) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.location_off, color: colors.error),
        title: const Text("Couldn't get your location"),
        subtitle: const Text(
            'Turn on location (GPS), allow TeamPulse to use it, then try '
            'again.'),
        trailing: TextButton(
          onPressed: controller.readLocation,
          child: const Text('Try again'),
        ),
      );
    }
    return const ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.place_outlined),
      title: Text('Your location is added when you take the photo.'),
    );
  }
}
