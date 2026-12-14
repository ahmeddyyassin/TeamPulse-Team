import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/project_repository.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// Create a project. The creator becomes its owner and a leader.
class CreateProjectScreen extends StatefulWidget {
  const CreateProjectScreen({super.key, this.repository});

  /// Tests pass a fake; the app uses the real repository.
  final ProjectRepository? repository;

  @override
  State<CreateProjectScreen> createState() => _CreateProjectScreenState();
}

class _CreateProjectScreenState extends State<CreateProjectScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = widget.repository ??
        ProjectRepository(context.read<SupabaseService>().client);
    try {
      final project = await repository.createProject(
        name: _name.text,
        description: _description.text,
      );
      if (!mounted) return;
      // Replace this form with the new project, so "back" returns to the list.
      context.pushReplacement(AppRoutes.projectDetail(project.id));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New project')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: _name,
                    label: 'Project name',
                    validator: Validators.projectName,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _description,
                    label: 'Description (optional)',
                    validator: Validators.projectDescription,
                    maxLines: 4,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  AppButton(
                    label: 'Create project',
                    isLoading: _saving,
                    onPressed: _create,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
