import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared file: changes need team approval.
///
/// Turns any error from Supabase into a short message for the user.
///
/// The database functions and triggers raise clear messages of their own,
/// for example "The deadline must be in the future", so those are shown as
/// they are. Raw SQL errors ("permission denied for table tasks",
/// "violates foreign key constraint ...") are never shown.
String friendlyError(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is AuthRetryableFetchException ||
      error.toString().contains('ClientException')) {
    return "Can't reach the server. Check your internet connection.";
  }
  if (error is PostgrestException) {
    const ownMessageCodes = {'42501', '23514', '23503', 'P0002'};
    final text = error.message.toLowerCase();
    final isRawSqlError = text.startsWith('permission denied') ||
        text.contains('violates') ||
        text.contains('duplicate key') ||
        text.contains('row-level security');
    if (ownMessageCodes.contains(error.code) && !isRawSqlError) {
      return error.message;
    }
    if (error.code == '42501' || text.contains('row-level security')) {
      return "You don't have permission to do that.";
    }
    if (error.code == 'PGRST116') {
      return "It doesn't exist any more, or you don't have access to it.";
    }
  }
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      return details['error'] as String;
    }
    if (error.status == 404) {
      return "This feature isn't set up on the server yet. "
          'Ask the project owner to deploy it.';
    }
  }
  return 'Something went wrong. Please try again.';
}
