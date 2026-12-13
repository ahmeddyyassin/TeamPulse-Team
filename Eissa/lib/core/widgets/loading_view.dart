import 'package:material_ui/material_ui.dart';

/// Shared file: changes need team approval.
///
/// A spinner in the middle of the screen, shown while data loads.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}
