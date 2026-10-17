import 'package:bloc/bloc.dart' show StateStreamableSource;
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:smart_travel_journal/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:smart_travel_journal/features/auth/presentation/cubit/auth_state.dart';
import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_state.dart';

class MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class MockSyncCubit extends MockCubit<SyncState> implements SyncCubit {}

List<BlocProvider<StateStreamableSource<Object?>>> authSyncProviders({
  AuthState auth = const AuthState(),
  SyncState sync = const SyncState(),
}) {
  final MockAuthCubit a = MockAuthCubit();
  final MockSyncCubit s = MockSyncCubit();
  whenListen(a, const Stream<AuthState>.empty(), initialState: auth);
  whenListen(s, const Stream<SyncState>.empty(), initialState: sync);
  return <BlocProvider<StateStreamableSource<Object?>>>[
    BlocProvider<AuthCubit>.value(value: a),
    BlocProvider<SyncCubit>.value(value: s),
  ];
}