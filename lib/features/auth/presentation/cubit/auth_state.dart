import 'package:equatable/equatable.dart';

import '../../domain/entities/auth_user.dart';

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.busy = false,
    this.errorMessage,
    this.sessionExpired = false,
  });

  final AuthStatus status;
  final AuthUser? user;

  final bool busy;
  final String? errorMessage;

  final bool sessionExpired;

  AuthState copyWith({bool? busy, String? errorMessage, bool clearError = false}) {
    return AuthState(
      status: status,
      user: user,
      busy: busy ?? this.busy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      sessionExpired: sessionExpired,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[status, user, busy, errorMessage, sessionExpired];
}