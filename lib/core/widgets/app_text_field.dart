import 'package:material_ui/material_ui.dart';

/// Shared file: changes need team approval.
///
/// A labelled text field for forms. Use it inside a `Form`, with a
/// validator from `core/utils/validators.dart`.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
    this.obscureText = false,
    this.keyboardType,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final bool obscureText; // true for passwords
  final TextInputType? keyboardType;
  final int maxLines; // more than 1 for descriptions

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      validator: validator,
      obscureText: obscureText,
      keyboardType: keyboardType,
      maxLines: maxLines,
    );
  }
}
