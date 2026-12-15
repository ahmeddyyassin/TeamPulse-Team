import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/services/notification_service.dart';

/// Work area E (see ARCHITECTURE.md section 9).
///
/// Shows when deadline reminders arrive, and whether the phone allows them.
/// The times are fixed for the MVP (changing them is postponed), so this
/// screen only displays them.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  Future<bool?>? _allowed;

  @override
  void initState() {
    super.initState();
    // Tests may build this screen without the service.
    final service = Provider.of<NotificationService?>(context, listen: false);
    _allowed = service?.notificationsAllowed();
  }

  @override
  Widget build(BuildContext context) {
    final times = NotificationService.reminderOffsets
        .map((offset) => '${offset.inHours} h')
        .join(' and ');
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.notifications_active_outlined, size: 48),
              const SizedBox(height: 12),
              Text(
                'You get a reminder $times before the deadline of each task '
                'assigned to you.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FutureBuilder<bool?>(
                future: _allowed,
                builder: (context, snapshot) {
                  if (snapshot.data == false) {
                    return Text(
                      'Notifications are turned off for TeamPulse. Turn them '
                      'on in your phone settings to get reminders.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
