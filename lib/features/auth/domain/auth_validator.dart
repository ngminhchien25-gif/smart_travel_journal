import '../../../core/error/failures.dart';

class AuthValidator {
  const AuthValidator._();

  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;
  static const int maxDisplayNameLength = 60;

  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static bool isValidEmail(String value) {
    final String t = value.trim();
    return t.length <= 254 && _email.hasMatch(t);
  }

  static Failure? validateLogin({
    required String email,
    required String password,
  }) {
    if (!isValidEmail(email)) return const ValidationFailure('Email không hợp lệ');
    if (password.isEmpty) return const ValidationFailure('Hãy nhập mật khẩu');
    if (password.runes.length > maxPasswordLength) {
      return const ValidationFailure('Mật khẩu quá dài');
    }
    return null;
  }

  static Failure? validateRegister({
    required String email,
    required String password,
    String? displayName,
  }) {
    if (!isValidEmail(email)) return const ValidationFailure('Email không hợp lệ');
    final int len = password.runes.length; 
    if (len < minPasswordLength || len > maxPasswordLength) {
      return const ValidationFailure('Mật khẩu phải từ 8 đến 128 ký tự');
    }
    if ((displayName?.trim().runes.length ?? 0) > maxDisplayNameLength) {
      return const ValidationFailure('Tên hiển thị tối đa 60 ký tự');
    }
    return null;
  }
}