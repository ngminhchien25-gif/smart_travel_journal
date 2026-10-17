import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/auth/domain/entities/auth_user.dart';
import 'package:smart_travel_journal/features/auth/presentation/cubit/auth_state.dart';
import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_state.dart';
import 'package:smart_travel_journal/features/sync/presentation/widgets/sync_status_bar.dart';

import '../../../helpers/auth_sync_test_providers.dart';

const AuthState signedIn = AuthState(
  status: AuthStatus.authenticated,
  user: AuthUser(id: 'alice', email: 'alice@example.com'),
);

Future<void> pump(
  WidgetTester tester, {
  required AuthState auth,
  SyncState sync = const SyncState(),
}) {
  return tester.pumpWidget(
    MultiBlocProvider(
      providers: authSyncProviders(auth: auth, sync: sync),
      child: const MaterialApp(home: Scaffold(body: SyncStatusBar())),
    ),
  );
}

void main() {
  testWidgets('chưa biết trạng thái đăng nhập: không hiện gì', (tester) async {
    await pump(tester, auth: const AuthState());
    expect(find.byType(ActionChip), findsNothing);
  });

  testWidgets('chưa đăng nhập: mời đăng nhập, chạm mở màn hình đăng nhập', (tester) async {
    await pump(tester,
        auth: const AuthState(status: AuthStatus.unauthenticated));

    expect(find.byKey(const ValueKey<String>('sync_bar_login')), findsOneWidget);
    expect(find.text('Đăng nhập để đồng bộ'), findsOneWidget);

    await tester.tap(find.byType(ActionChip));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('auth_submit')), findsOneWidget);
  });

  testWidgets('đã đăng nhập: hiện số thay đổi chờ đồng bộ', (tester) async {
    await pump(tester,
        auth: signedIn,
        sync: const SyncState(status: SyncStatus.success, pendingCount: 2));

    expect(find.byKey(const ValueKey<String>('sync_bar_status')), findsOneWidget);
    expect(find.text('2 chờ đồng bộ'), findsOneWidget);
  });

  testWidgets('đang đồng bộ: có vòng xoay', (tester) async {
    await pump(tester,
        auth: signedIn, sync: const SyncState(status: SyncStatus.syncing));

    expect(find.text('Đang đồng bộ...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('lỗi đồng bộ: hiện nhãn lỗi', (tester) async {
    await pump(tester,
        auth: signedIn, sync: const SyncState(status: SyncStatus.failure));
    expect(find.text('Lỗi đồng bộ'), findsOneWidget);
  });
}