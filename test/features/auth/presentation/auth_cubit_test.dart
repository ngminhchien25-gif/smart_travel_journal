import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/auth/domain/entities/auth_user.dart';
import 'package:smart_travel_journal/features/auth/domain/repositories/auth_repository.dart';
import 'package:smart_travel_journal/features/auth/domain/usecases/login.dart';
import 'package:smart_travel_journal/features/auth/domain/usecases/register.dart';
import 'package:smart_travel_journal/features/auth/domain/usecases/session_usecases.dart';
import 'package:smart_travel_journal/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:smart_travel_journal/features/auth/presentation/cubit/auth_state.dart';

const AuthUser alice = AuthUser(id: 'alice', email: 'alice@example.com');

class FakeRepo extends Fake implements AuthRepository {
  final StreamController<bool> session = StreamController<bool>.broadcast();
  int unsynced = 0;

  @override
  Stream<bool> watchSession() => session.stream;

  @override
  Future<int> unsyncedCount() async => unsynced;
}

class FakeLogin extends Fake implements Login {
  Either<Failure, AuthUser> result = const Right<Failure, AuthUser>(alice);
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<Either<Failure, AuthUser>> call(LoginParams params) async {
    calls++;
    await gate?.future;
    return result;
  }
}

class FakeRegister extends Fake implements Register {
  Either<Failure, AuthUser> result = const Right<Failure, AuthUser>(alice);

  @override
  Future<Either<Failure, AuthUser>> call(RegisterParams params) async => result;
}

class FakeLogout extends Fake implements Logout {
  Either<Failure, Unit> result = const Right<Failure, Unit>(unit);
  Completer<void>? gate;

  @override
  Future<Either<Failure, Unit>> call(NoAuthParams params) async {
    await gate?.future;
    return result;
  }
}

class FakeGetCurrentUser extends Fake implements GetCurrentUser {
  AuthUser? user;

  @override
  Future<Either<Failure, AuthUser?>> call(NoAuthParams params) async =>
      Right<Failure, AuthUser?>(user);
}

void main() {
  late FakeRepo repo;
  late FakeLogin login;
  late FakeRegister register;
  late FakeLogout logout;
  late FakeGetCurrentUser current;
  late AuthCubit cubit;

  setUp(() {
    repo = FakeRepo();
    login = FakeLogin();
    register = FakeRegister();
    logout = FakeLogout();
    current = FakeGetCurrentUser();
    cubit = AuthCubit(
      login: login,
      register: register,
      logout: logout,
      getCurrentUser: current,
      repository: repo,
    );
  });

  tearDown(() async {
    await cubit.close();
    await repo.session.close();
  });

  test('start: có phiên lưu sẵn -> authenticated', () async {
    current.user = alice;
    await cubit.start();
    expect(cubit.state.status, AuthStatus.authenticated);
    expect(cubit.state.user, alice);
  });

  test('start: không có phiên -> unauthenticated', () async {
    await cubit.start();
    expect(cubit.state.status, AuthStatus.unauthenticated);
    expect(cubit.state.user, isNull);
  });

  test('login thành công: phát busy rồi authenticated', () async {
    await cubit.start();
    final List<AuthState> states = <AuthState>[];
    final StreamSubscription<AuthState> sub = cubit.stream.listen(states.add);

    await cubit.login(email: 'alice@example.com', password: 'secret123');
    await pumpEventQueue();
    await sub.cancel();

    expect(states.first.busy, isTrue);
    expect(states.last.status, AuthStatus.authenticated);
    expect(states.last.user, alice);
    expect(states.last.busy, isFalse);
  });

  test('login thất bại: giữ unauthenticated, hết bận, có thông báo lỗi', () async {
    await cubit.start();
    login.result = const Left<Failure, AuthUser>(ServerFailure('Sai mật khẩu'));

    await cubit.login(email: 'a@b.c', password: 'x');

    expect(cubit.state.status, AuthStatus.unauthenticated);
    expect(cubit.state.busy, isFalse);
    expect(cubit.state.errorMessage, 'Sai mật khẩu');
  });

  test('login khi đang bận: bỏ qua lần gọi thứ hai', () async {
    await cubit.start();
    login.gate = Completer<void>();

    final Future<void> first = cubit.login(email: 'a@b.c', password: 'x');
    await cubit.login(email: 'a@b.c', password: 'x');
    expect(login.calls, 1);

    login.gate!.complete();
    await first;
    expect(cubit.state.status, AuthStatus.authenticated);
  });

  test('register thành công -> authenticated', () async {
    await cubit.start();
    await cubit.register(email: 'alice@example.com', password: 'secret123');
    expect(cubit.state.status, AuthStatus.authenticated);
  });

  test('clearError xóa thông báo lỗi', () async {
    await cubit.start();
    login.result = const Left<Failure, AuthUser>(ServerFailure('Lỗi'));
    await cubit.login(email: 'a@b.c', password: 'x');
    expect(cubit.state.errorMessage, isNotNull);

    cubit.clearError();
    expect(cubit.state.errorMessage, isNull);
  });

  test('mất phiên ngoài ý muốn: về unauthenticated và đánh dấu sessionExpired', () async {
    current.user = alice;
    await cubit.start();

    repo.session.add(false);
    await pumpEventQueue();

    expect(cubit.state.status, AuthStatus.unauthenticated);
    expect(cubit.state.sessionExpired, isTrue);
    expect(cubit.state.errorMessage, isNotNull);
  });

  test('có phiên (true) khi đang đăng nhập: không đổi gì', () async {
    current.user = alice;
    await cubit.start();

    repo.session.add(true);
    await pumpEventQueue();

    expect(cubit.state.status, AuthStatus.authenticated);
  });

  test('logout chủ động: mất token trong lúc đăng xuất KHÔNG bị coi là hết hạn', () async {
    current.user = alice;
    await cubit.start();
    logout.gate = Completer<void>();

    final Future<void> pending = cubit.logout();
    repo.session.add(false); // token bị xóa giữa chừng
    await pumpEventQueue();
    logout.gate!.complete();
    await pending;

    expect(cubit.state.status, AuthStatus.unauthenticated);
    expect(cubit.state.sessionExpired, isFalse);
    expect(cubit.state.errorMessage, isNull);
  });

  test('logout: xóa dữ liệu lỗi vẫn đăng xuất và báo lỗi', () async {
    current.user = alice;
    await cubit.start();
    logout.result = const Left<Failure, Unit>(CacheFailure('Không xóa được'));

    await cubit.logout();

    expect(cubit.state.status, AuthStatus.unauthenticated);
    expect(cubit.state.errorMessage, 'Không xóa được');
  });

  test('pendingChanges lấy số ghi chú chưa đồng bộ', () async {
    repo.unsynced = 4;
    expect(await cubit.pendingChanges(), 4);
  });
}