import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/project_member.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/project_repository.dart';
import '../state/project_detail_controller.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// Team management for one project: everyone sees the members; leaders add
/// members by email and remove members they're allowed to remove.
/// (Changing roles isn't built: no requirement needs it.)
class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key, required this.projectId, this.repository});

  final String projectId;

  /// Tests pass a fake; the app uses the real repository.
  final ProjectRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return ProjectDetailController(
          repository: repository ?? ProjectRepository(supabase.client),
          projectId: projectId,
          userId: supabase.currentUserId,
        )..load();
      },
      child: const _MembersView(),
    );
  }
}

class _MembersView extends StatelessWidget {
  const _MembersView();

  void _show(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add(BuildContext context) async {
    final controller = context.read<ProjectDetailController>();
    final email = await showDialog<String>(
      context: context,
      builder: (_) => const _AddMemberDialog(),
    );
    if (email == null) return;
    String? added;
    final problem =
        await controller.addMember(email, onAdded: (name) => added = name);
    if (!context.mounted) return;
    _show(context, problem ?? 'Added $added to the project.');
  }

  Future<void> _remove(BuildContext context, ProjectMember member) async {
    final controller = context.read<ProjectDetailController>();
    final name = controller.nameOf(member.userId);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $name?'),
        content: const Text('Their unfinished tasks become unassigned, and '
            'their proofs waiting for review are withdrawn.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final problem = await controller.removeMember(member);
    if (!context.mounted) return;
    _show(context, problem ?? '$name was removed.');
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProjectDetailController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Members')),
      floatingActionButton: controller.isLeader
          ? FloatingActionButton.extended(
              onPressed: controller.isBusy ? null : () => _add(context),
              icon: const Icon(Icons.person_add),
              label: const Text('Add member'),
            )
          : null,
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, ProjectDetailController controller) {
    if (controller.isLoading && controller.members.isEmpty) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    return RefreshIndicator(
      onRefresh: controller.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
        children: [
          for (final member in controller.members)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: ListTile(
                  leading:
                      UserAvatar(name: controller.nameOf(member.userId)),
                  title: Text(
                    controller.nameOf(member.userId) +
                        (member.userId == controller.userId ? ' (you)' : ''),
                  ),
                  subtitle: Text(controller.isOwnerMember(member)
                      ? 'Owner · ${member.role.label}'
                      : member.role.label),
                  trailing: controller.canRemove(member)
                      ? IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.person_remove_outlined),
                          onPressed: controller.isBusy
                              ? null
                              : () => _remove(context, member),
                        )
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Asks for the new member's email. Returns it, or null if cancelled.
class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog();

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _email.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add member'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email',
            helperText: 'They need a TeamPulse account.',
          ),
          validator: Validators.email,
          onFieldSubmitted: (_) => _confirm(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('Add')),
      ],
    );
  }
}
