import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/storage/token_storage.dart';
import 'package:smart_travel_journal/features/auth/data/datasources/auth_profile_store.dart';
import 'package:smart_travel_journal/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:smart_travel_journal/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:smart_travel_journal/features/auth/domain/entities/auth_user.dart';
import 'package:smart_travel_journal/features/auth/domain/local_user_data.dart';

const AuthUser alice = AuthUser(id: 'alice', email: 'alice@example.com', displayName: 'Alice');
const AuthUser bob = AuthUser(id: 'bob', email: 'bob@example.com');

final List<String> log = <String>[];

class FakeRemote implements AuthRemoteDataSource {
  Either<Failure, AuthSession> session = Right<Failure, AuthSession>(session_(alice));
  Either<Failure, AuthUser> meResult = const Right<Failure, AuthUser>(alice);

  static AuthSession session_(AuthUser u) =>
      AuthSession(accessToken: 'acc-${u.id}', refreshToken: 'ref-${u.id}', user: u);

  @override
  Future<Either<Failure, AuthSession>> login({required String email, required String password}) async => session;

  @override
  Future<Either<Failure, AuthSession>> register({
    required String email,
    required String password,
    String? displayName,
  }) async =>
      session;

  @override
  Future<Either<Failure, AuthUser>> me() async => meResult;
}

class FakeTokens implements TokenStorage {
  String? access;
  String? refresh;
  final StreamController<bool> controller = StreamController<bool>.broadcast();

  @override
  Future<String?> readAccessToken() async => access;
  @override
  Future<String?> readRefreshToken() async => refresh;
  @override
  Future<void> save({required String accessToken, required String refreshToken}) async {
    log.add('tokens.save');
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> clear() async {
    log.add('tokens.clear');
    access = null;
    refresh = null;
  }

  @override
  Stream<bool> watchHasSession() => controller.stream;
}

class FakeProfile implements AuthProfileStore {
  AuthUser? user;
  @override
  Future<AuthUser?> read() async => user;
  @override
  Future<void> save(AuthUser u) async {
    log.add('profile.save');
    user = u;
  }

  @override
  Future<void> clear() async {
    log.add('profile.clear');
    user = null;
  }
}

class FakeLocalData implements LocalUserData {
  int unsynced = 0;
  int wipes = 0;
  Object? wipeError;

  @override
  Future<int> unsyncedCount() async => unsynced;
  @override
  Future<void> wipe() async {
    log.add('wipe');
    if (wipeError != null) throw wipeError!;
    wipes++;
  }
}

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

void main() {
  late FakeRemote remote;
  late FakeTokens tokens;
  late FakeProfile profile;
  late FakeLocalData localData;
  late AuthRepositoryImpl repo;

  setUp(() {
    log.clear();
    remote = FakeRemote();
    tokens = FakeTokens();
    profile = FakeProfile();
    localData = FakeLocalData();
    repo = AuthRepositoryImpl(
      remote: remote, tokens: tokens, profile: profile, localData: localData,
    );
  });

  Future<Either<Failure, AuthUser>> loginAs(AuthUser u) {
    remote.session = Right<Failure, AuthSession>(FakeRemote.session_(u));
    return repo.login(email: u.email, password: 'matkhau123');
  }

  group('đăng nhập', () {
    test('thành công: lưu token và hồ sơ, trả người dùng', () async {
      expect(unwrap(await loginAs(alice)), alice);
      expect(tokens.access, 'acc-alice');
      expect(tokens.refresh, 'ref-alice');
      expect(profile.user, alice);
    });

    test('đăng ký cũng lưu phiên như đăng nhập', () async {
      remote.session = Right<Failure, AuthSession>(FakeRemote.session_(alice));
      unwrap(await repo.register(email: 'alice@example.com', password: 'matkhau123'));
      expect(tokens.access, 'acc-alice');
      expect(profile.user, alice);
    });

    test('thất bại: trả lỗi và KHÔNG lưu hay xóa gì', () async {
      remote.session = const Left<Failure, AuthSession>(ValidationFailure('Email hoặc mật khẩu không đúng'));

      final Either<Failure, AuthUser> r = await repo.login(email: 'a@b.co', password: 'x');

      expect(r.isLeft(), isTrue);
      expect(tokens.access, isNull);
      expect(profile.user, isNull);
      expect(localData.wipes, 0);
    });
  });

  group('dữ liệu theo tài khoản', () {
    test('lần đầu đăng nhập (máy chưa gắn với ai): dữ liệu hiện có được nhận, không xóa',
        () async {
      await loginAs(alice);
      expect(localData.wipes, 0);
    });

    test('cùng người đăng nhập lại: không xóa', () async {
      profile.user = alice;
      await loginAs(alice);
      expect(localData.wipes, 0);
    });

    test('người KHÁC đăng nhập sau khi phiên cũ hết hạn: xóa dữ liệu của người trước, rồi mới lưu',
        () async {
      profile.user = alice; 

      await loginAs(bob);

      expect(localData.wipes, 1);
      expect(log, <String>['wipe', 'tokens.save', 'profile.save']);
      expect(profile.user, bob);
    });
  });

  group('đăng xuất', () {
    test('xóa token trước, rồi dữ liệu, rồi hồ sơ', () async {
      await loginAs(alice);
      log.clear();

      unwrap(await repo.logout());

      expect(log, <String>['tokens.clear', 'wipe', 'profile.clear']);
      expect(tokens.access, isNull);
      expect(profile.user, isNull);
    });

    test('xóa dữ liệu lỗi: báo lỗi, token đã mất, hồ sơ còn để lần đăng nhập sau dọn', () async {
      await loginAs(alice);
      localData.wipeError = HiveError('hỏng');

      final Either<Failure, Unit> r = await repo.logout();

      expect(r.fold((Failure f) => f, (_) => null), isA<CacheFailure>());
      expect(tokens.access, isNull);
      expect(profile.user, alice);
    });
  });

  group('phiên hiện tại', () {
    test('có token và hồ sơ: trả người dùng', () async {
      tokens.access = 'a';
      profile.user = alice;
      expect(await repo.currentUser(), alice);
    });

    test('thiếu token (hết hạn/đăng xuất) thì không có người dùng dù hồ sơ còn', () async {
      profile.user = alice;
      expect(await repo.currentUser(), isNull);
    });

    test('có token nhưng chưa có hồ sơ: null', () async {
      tokens.access = 'a';
      expect(await repo.currentUser(), isNull);
    });

    test('refreshProfile lưu hồ sơ mới', () async {
      remote.meResult = const Right<Failure, AuthUser>(
        AuthUser(id: 'alice', email: 'alice@example.com', displayName: 'Tên mới'),
      );
      expect(unwrap(await repo.refreshProfile()).displayName, 'Tên mới');
      expect(profile.user?.displayName, 'Tên mới');
    });

    test('refreshProfile lỗi: giữ nguyên hồ sơ cũ', () async {
      profile.user = alice;
      remote.meResult = const Left<Failure, AuthUser>(NetworkFailure('mất mạng'));

      expect((await repo.refreshProfile()).isLeft(), isTrue);
      expect(profile.user, alice);
    });

    test('unsyncedCount và watchSession được chuyển tiếp', () async {
      localData.unsynced = 3;
      expect(await repo.unsyncedCount(), 3);

      final List<bool> events = <bool>[];
      final sub = repo.watchSession().listen(events.add);
      tokens.controller.add(false);
      await pumpEventQueue();
      expect(events, <bool>[false]);
      await sub.cancel();
    });
  });
}