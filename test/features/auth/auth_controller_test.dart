import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teampulse_1/features/auth/data/auth_repository.dart';
import 'package:teampulse_1/features/auth/state/auth_controller.dart';

import '../../helpers/fake_auth.dart';

/// A repository that never calls Supabase: it throws [error] if set.
class _FakeRepository extends AuthRepository {
  _FakeRepository() : super(FakeAuth().client);

  Object? error;
  bool registerLogsIn = true;
  String? lastFullName;

  @override
  Future<void> logIn({required String email, required String password}) async {
    if (error != null) throw error!;
  }

  @override
  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    lastFullName = fullName;
    if (error != null) throw error!;
    return registerLogsIn;
  }
}

void main() {
  late _FakeRepository repository;
  late AuthController controller;

  setUp(() {
    repository = _FakeRepository();
    controller = AuthController(repository);
  });

  test('successful log in leaves no error', () async {
    await controller.logIn(email: 'a@b.com', password: 'secret1');
    expect(controller.error, isNull);
    expect(controller.isLoading, isFalse);
  });

  test('wrong password shows a friendly message', () async {
    repository.error =
        const AuthApiException('Invalid', code: 'invalid_credentials');
    await controller.logIn(email: 'a@b.com', password: 'wrong12');
    expect(controller.error, 'Wrong email or password.');
    expect(controller.isLoading, isFalse);
  });

  test('existing email on register shows a friendly message', () async {
    repository.error =
        const AuthApiException('exists', code: 'user_already_exists');
    await controller.register(
      fullName: 'Sara',
      email: 'a@b.com',
      password: 'secret1',
    );
    expect(controller.error, 'An account with this email already exists.');
  });

  test('no internet shows a connection message', () async {
    repository.error = AuthRetryableFetchException();
    await controller.logIn(email: 'a@b.com', password: 'secret1');
    expect(controller.error, contains("Can't reach the server"));
  });

  test('unknown errors show a generic message', () async {
    repository.error = Exception('boom');
    await controller.logIn(email: 'a@b.com', password: 'secret1');
    expect(controller.error, 'Something went wrong. Please try again.');
  });

  test('register without a session asks the user to log in', () async {
    repository.registerLogsIn = false;
    await controller.register(
      fullName: 'Sara',
      email: 'a@b.com',
      password: 'secret1',
    );
    expect(controller.error, 'Account created. Please log in.');
  });

  test('a new attempt clears the old error', () async {
    repository.error =
        const AuthApiException('Invalid', code: 'invalid_credentials');
    await controller.logIn(email: 'a@b.com', password: 'wrong12');
    repository.error = null;
    await controller.logIn(email: 'a@b.com', password: 'secret1');
    expect(controller.error, isNull);
  });
}
