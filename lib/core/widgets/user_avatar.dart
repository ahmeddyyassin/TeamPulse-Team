import 'package:material_ui/material_ui.dart';

/// Shared file: changes need team approval.
///
/// A circle with a person's initials, for example "SA" for "Sara Ali".
/// (Profile pictures aren't used in v1.) Get [name] with `displayName(...)`
/// from `core/utils/text_helpers.dart`.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.radius = 20});

  final String name;
  final double radius;

  /// The first letter of the first two words, in capitals.
  static String initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return '?';
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(radius: radius, child: Text(initials(name)));
  }
}
