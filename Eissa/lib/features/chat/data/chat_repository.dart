import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/message.dart';
import '../../../core/models/profile.dart';

/// Work area E (see ARCHITECTURE.md section 9).
///
/// Group chat messages for one project, live through Supabase Realtime.
class ChatRepository {
  ChatRepository(this._client);

  final SupabaseClient _client;

  /// Every message of the project, oldest first. Emits the whole list again
  /// whenever someone sends a message.
  Stream<List<Message>> watchMessages(String projectId) {
    return _client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('project_id', projectId)
        .order('created_at')
        .map((rows) => rows.map(Message.fromJson).toList());
  }

  /// Profiles of the project's current members, by user id, for names.
  /// People who left aren't included (their profile can't be read).
  Future<Map<String, Profile>> fetchMemberProfiles(String projectId) async {
    final rows = await _client
        .from('project_members')
        .select('profiles(*)')
        .eq('project_id', projectId);
    final profiles = <String, Profile>{};
    for (final row in rows) {
      final json = row['profiles'] as Map<String, dynamic>?;
      if (json == null) continue;
      final profile = Profile.fromJson(json);
      profiles[profile.id] = profile;
    }
    return profiles;
  }

  /// The database sets the sender to the current user.
  Future<void> sendMessage({
    required String projectId,
    required String content,
  }) async {
    await _client
        .from('messages')
        .insert(Message.insertJson(projectId: projectId, content: content));
  }
}
