import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/auth/domain/auth_validator.dart';
import 'package:smart_travel_journal/features/auth/domain/entities/auth_user.dart';
import 'package:smart_travel_journal/features/auth/domain/repositories/auth_repository.dart';
import 'package:smart_travel_journal/features/auth/domain/usecases/login.dart';
import 'package:smart_travel_journal/features/auth/domain/usecases/register.dart';
import 'package:smart_travel_journal/features/auth/domain/usecases/session_usecases.dart';

const AuthUser user = AuthUser(id: 'u1', email: 'a@example.com');

class FakeAuthRepository implements AuthRepository {
  String? lastEmail;
  String? lastPassword;
  String? lastName;
  int calls = 0;
  AuthUser? current;
  int logouts = 0;

  @override
  Future<Either<Failure, AuthUser>> login({
    required String email,
    required String password,
  }) async {
    calls++;
    lastEmail = email;
    lastPassword = password;
    return const Right<Failure, AuthUser>(user);
  }

  @override
  Future<Either<Failure, AuthUser>> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    calls++;
    lastEmail = email;
    lastPassword = password;
    lastName = displayName;
    return const Right<Failure, AuthUser>(user);
  }

  @override
  Future<AuthUser?> currentUser() async => current;
  @override
  Future<Either<Failure, AuthUser>> refreshProfile() async =>
      const Right<Failure, AuthUser>(user);
  @override
  Future<Either<Failure, Unit>> logout() async {
    logouts++;
    return const Right<Failure, Unit>(unit);
  }

  @override
  Future<int> unsyncedCount() async => 0;
  @override
  Stream<bool> watchSession() => const Stream<bool>.empty();
}

Failure? left<T>(Either<Failure, T> e) => e.fold<Failure?>((Failure f) => f, (_) => null);

void main() {
  group('AuthValidator', () {
    test('email hợp lệ và không hợp lệ', () {
      for (final String ok in <String>['a@b.co', ' a@b.co ', 'ten.ho+x@mail.example.com']) {
        expect(AuthValidator.isValidEmail(ok), isTrue, reason: ok);
      }
      for (final String bad in <String>['', 'a', 'a@b', '@b.co', 'a@.co', 'a b@c.co', 'a@@b.co']) {
        expect(AuthValidator.isValidEmail(bad), isFalse, reason: bad);
      }
    });

    test('email quá dài bị từ chối', () {
      expect(AuthValidator.isValidEmail('${'a' * 250}@b.co'), isFalse);
    });

    test('mật khẩu đăng ký: biên 8 và 128 ký tự', () {
      expect(AuthValidator.validateRegister(email: 'a@b.co', password: 'a' * 7), isNotNull);
      expect(AuthValidator.validateRegister(email: 'a@b.co', password: 'a' * 8), isNull);
      expect(AuthValidator.validateRegister(email: 'a@b.co', password: 'a' * 128), isNull);
      expect(AuthValidator.validateRegister(email: 'a@b.co', password: 'a' * 129), isNotNull);
    });

    test('mật khẩu đếm theo ký tự chứ không theo đơn vị UTF-16', () {
      expect(AuthValidator.validateRegister(email: 'a@b.co', password: '😀' * 8), isNull);
      expect(AuthValidator.validateRegister(email: 'a@b.co', password: '😀' * 7), isNotNull);
    });

    test('tên hiển thị tối đa 60 ký tự', () {
      expect(
        AuthValidator.validateRegister(email: 'a@b.co', password: 'a' * 8, displayName: 'a' * 60),
        isNull,
      );
      expect(
        AuthValidator.validateRegister(email: 'a@b.co', password: 'a' * 8, displayName: 'a' * 61),
        isNotNull,
      );
    });

    test('đăng nhập: không đòi mật khẩu dài tối thiểu (tài khoản cũ), nhưng không được rỗng',
        () {
      expect(AuthValidator.validateLogin(email: 'a@b.co', password: 'x'), isNull);
      expect(AuthValidator.validateLogin(email: 'a@b.co', password: ''), isNotNull);
      expect(AuthValidator.validateLogin(email: 'sai', password: 'x'), isNotNull);
      expect(AuthValidator.validateLogin(email: 'a@b.co', password: 'a' * 129), isNotNull);
    });
  });

  group('Login', () {
    test('đầu vào sai: ValidationFailure và KHÔNG gọi repository', () async {
      final FakeAuthRepository repo = FakeAuthRepository();
      final Failure? f = left(await Login(repo)(const LoginParams(email: 'sai', password: 'x')));
      expect(f, isA<ValidationFailure>());
      expect(repo.calls, 0);
    });

    test('cắt khoảng trắng của email nhưng giữ nguyên mật khẩu', () async {
      final FakeAuthRepository repo = FakeAuthRepository();
      await Login(repo)(const LoginParams(email: '  a@b.co  ', password: ' mk có cách '));
      expect(repo.lastEmail, 'a@b.co');
      expect(repo.lastPassword, ' mk có cách ');
    });
  });

  group('Register', () {
    test('đầu vào sai: không gọi repository', () async {
      final FakeAuthRepository repo = FakeAuthRepository();
      final Failure? f = left(await Register(repo)(
        const RegisterParams(email: 'a@b.co', password: 'ngan'),
      ));
      expect(f, isA<ValidationFailure>());
      expect(repo.calls, 0);
    });

    test('tên hiển thị được cắt khoảng trắng; rỗng thì thành null', () async {
      final FakeAuthRepository repo = FakeAuthRepository();
      await Register(repo)(
        const RegisterParams(email: 'a@b.co', password: 'matkhau123', displayName: '  Thu  '),
      );
      expect(repo.lastName, 'Thu');

      await Register(repo)(
        const RegisterParams(email: 'a@b.co', password: 'matkhau123', displayName: '   '),
      );
      expect(repo.lastName, isNull);
    });
  });

  group('phiên', () {
    test('GetCurrentUser trả người dùng hiện tại hoặc null', () async {
      final FakeAuthRepository repo = FakeAuthRepository();
      expect((await GetCurrentUser(repo)(const NoAuthParams())).getOrElse((_) => null), isNull);

      repo.current = user;
      expect((await GetCurrentUser(repo)(const NoAuthParams())).getOrElse((_) => null), user);
    });

    test('Logout chuyển xuống repository', () async {
      final FakeAuthRepository repo = FakeAuthRepository();
      await Logout(repo)(const NoAuthParams());
      expect(repo.logouts, 1);
    });
  });
}