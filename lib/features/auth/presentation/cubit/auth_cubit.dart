import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/either_x.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/login.dart';
import '../../domain/usecases/register.dart';
import '../../domain/usecases/session_usecases.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required Login login,
    required Register register,
    required Logout logout,
    required GetCurrentUser getCurrentUser,
    required AuthRepository repository,
  })  : _login = login,
        _register = register,
        _logout = logout,
        _getCurrentUser = getCurrentUser,
        _repository = repository,
        super(const AuthState());

  final Login _login;
  final Register _register;
  final Logout _logout;
  final GetCurrentUser _getCurrentUser;
  final AuthRepository _repository;

  StreamSubscription<bool>? _sessionSub;
  bool _loggingOut = false;

  Future<void> start() async {
    final AuthUser? user =
        (await _getCurrentUser(const NoAuthParams())).rightOrNull;
    if (isClosed) return;
    emit(AuthState(
      status: user == null ? AuthStatus.unauthenticated : AuthStatus.authenticated,
      user: user,
    ));
    await _sessionSub?.cancel();
    _sessionSub = _repository.watchSession().listen(_onSession);
  }

  void _onSession(bool hasSession) {
    if (hasSession || state.status != AuthStatus.authenticated || _loggingOut) return;
    emit(const AuthState(
      status: AuthStatus.unauthenticated,
      sessionExpired: true,
      errorMessage: 'Phiên đăng nhập đã hết hạn, hãy đăng nhập lại',
    ));
  }

  Future<void> login({required String email, required String password}) async {
    if (state.busy) return;
    emit(state.copyWith(busy: true, clearError: true));
    final result = await _login(LoginParams(email: email, password: password));
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, errorMessage: f.message)),
      (AuthUser u) =>
          emit(AuthState(status: AuthStatus.authenticated, user: u)),
    );
  }

  Future<void> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (state.busy) return;
    emit(state.copyWith(busy: true, clearError: true));
    final result = await _register(RegisterParams(
      email: email,
      password: password,
      displayName: displayName,
    ));
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, errorMessage: f.message)),
      (AuthUser u) =>
          emit(AuthState(status: AuthStatus.authenticated, user: u)),
    );
  }

  Future<int> pendingChanges() => _repository.unsyncedCount();

  Future<void> logout() async {
    if (state.busy) return;
    emit(state.copyWith(busy: true, clearError: true));
    _loggingOut = true;
    final result = await _logout(const NoAuthParams());
    _loggingOut = false;
    if (isClosed) return;
    emit(AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: result.fold((f) => f.message, (_) => null),
    ));
  }

  void clearError() {
    if (state.errorMessage != null) emit(state.copyWith(clearError: true));
  }

  @override
  Future<void> close() async {
    await _sessionSub?.cancel();
    return super.close();
  }
}