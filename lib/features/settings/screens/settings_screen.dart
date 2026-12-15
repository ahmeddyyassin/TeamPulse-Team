import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/profile.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/user_avatar.dart';

/// Work area A (see ARCHITECTURE.md section 9).
///
/// The Settings tab: your name, light/dark mode (ThemeController), the
/// reminder times (opens /settings/notifications) and log out.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Future<Profile?> _profile;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _profile = _loadProfile();
  }

  /// Reads the user's own profile row, or null if it can't be loaded.
  Future<Profile?> _loadProfile() async {
    final supabase = context.read<SupabaseService>();
    final userId = supabase.currentUserId;
    if (userId == null) return null;
    try {
      final row = await supabase.client
          .from('profiles')
          .select()
          .eq('id', userId)
          .single();
      return Profile.fromJson(row);
    } catch (_) {
      return null;
    }
  }

  /// Logs out. The router notices and opens /login by itself.
  Future<void> _logOut() async {
    setState(() => _loggingOut = true);
    try {
      await context.read<SupabaseService>().client.auth.signOut();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loggingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't log out. Please try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    final email =
        context.read<SupabaseService>().client.auth.currentUser?.email ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              FutureBuilder<Profile?>(
                future: _profile,
                builder: (context, snapshot) {
                  final loading =
                      snapshot.connectionState != ConnectionState.done;
                  final name = snapshot.data?.fullName;
                  return ListTile(
                    leading: UserAvatar(name: name ?? email),
                    title: Text(loading ? 'Loading…' : name ?? email),
                    subtitle: name != null ? Text(email) : null,
                  );
                },
              ),
              const Divider(),
              const ListTile(title: Text('Appearance')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {theme.themeMode},
                  onSelectionChanged: (selection) =>
                      theme.setThemeMode(selection.first),
                ),
              ),
              const SizedBox(height: 8),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Reminder times'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.notificationSettings),
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.logout,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Log out',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                trailing: _loggingOut
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _loggingOut ? null : _logOut,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
