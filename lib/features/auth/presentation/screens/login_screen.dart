import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../sync/presentation/cubit/sync_cubit.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _name = TextEditingController();
  bool _register = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final AuthCubit cubit = context.read<AuthCubit>();
    if (_register) {
      cubit.register(
        email: _email.text,
        password: _password.text,
        displayName: _name.text,
      );
    } else {
      cubit.login(email: _email.text, password: _password.text);
    }
  }

  void _toggleMode() {
    setState(() => _register = !_register);
    context.read<AuthCubit>().clearError();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listenWhen: (AuthState p, AuthState c) =>
          c.status == AuthStatus.authenticated &&
          p.status != AuthStatus.authenticated,
      listener: (BuildContext context, AuthState s) {
        context.read<SyncCubit>().setSignedIn(true);
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      },
      builder: (BuildContext context, AuthState s) {
        return Scaffold(
          appBar: AppBar(title: Text(_register ? 'Đăng ký' : 'Đăng nhập')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Ghi chú trên máy sẽ được đồng bộ với tài khoản này.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                if (_register) ...<Widget>[
                  TextField(
                    key: const ValueKey<String>('auth_name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const <String>[AutofillHints.name],
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị (không bắt buộc)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  key: const ValueKey<String>('auth_email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const <String>[AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey<String>('auth_password'),
                  controller: _password,
                  obscureText: _obscure,
                  autofillHints: <String>[
                    _register ? AutofillHints.newPassword : AutofillHints.password,
                  ],
                  onSubmitted: (_) => s.busy ? null : _submit(),
                  decoration: InputDecoration(
                    labelText: _register ? 'Mật khẩu (từ 8 ký tự)' : 'Mật khẩu',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                      icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                if (s.errorMessage != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    s.errorMessage!,
                    key: const ValueKey<String>('auth_error'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey<String>('auth_submit'),
                  onPressed: s.busy ? null : _submit,
                  child: s.busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_register ? 'Đăng ký' : 'Đăng nhập'),
                ),
                TextButton(
                  key: const ValueKey<String>('auth_toggle'),
                  onPressed: s.busy ? null : _toggleMode,
                  child: Text(
                    _register
                        ? 'Đã có tài khoản? Đăng nhập'
                        : 'Chưa có tài khoản? Đăng ký',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}