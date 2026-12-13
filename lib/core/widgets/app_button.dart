import 'package:material_ui/material_ui.dart';

/// Shared file: changes need team approval.
///
/// The main button of a form, for example "Log in" or "Save".
/// While [isLoading] is true it shows a small spinner and can't be pressed,
/// so the user can't send the same form twice.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed; // null = disabled
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }
}
