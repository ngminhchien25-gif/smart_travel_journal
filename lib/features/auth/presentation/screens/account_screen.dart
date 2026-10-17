import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../journey/presentation/journey_format.dart';
import '../../../sync/presentation/cubit/sync_cubit.dart';
import '../../../sync/presentation/cubit/sync_state.dart';
import '../../../sync/presentation/sync_status_label.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final AuthCubit auth = context.read<AuthCubit>();
    final SyncCubit sync = context.read<SyncCubit>();

    final int pending = await auth.pendingChanges();
    if (!context.mounted) return;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: Text(
          pending > 0
              ? 'Còn $pending ghi chú chưa đồng bộ. Đăng xuất sẽ xóa chúng khỏi máy này '
                  'và không thể khôi phục.\n\nHành trình vẫn được giữ trên máy.'
              : 'Các ghi chú đã được lưu trên máy chủ. Đăng xuất sẽ xóa chúng khỏi máy '
                  'này; đăng nhập lại để tải về.\n\nHành trình vẫn được giữ trên máy.',
        ),
        actions: <Widget>[
          TextButton(
            key: const ValueKey<String>('logout_cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey<String>('logout_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    await sync.pause();
    await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthCubit, AuthState>(
      listenWhen: (AuthState p, AuthState c) =>
          c.status == AuthStatus.unauthenticated &&
          p.status != AuthStatus.unauthenticated,
      listener: (BuildContext context, AuthState s) {
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Tài khoản')),
        body: BlocBuilder<AuthCubit, AuthState>(
          builder: (BuildContext context, AuthState auth) {
            final user = auth.user;
            if (user == null) {
              return const Center(child: Text('Chưa đăng nhập'));
            }
            return ListView(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.account_circle, size: 40),
                  title: Text(user.displayName ?? user.email),
                  subtitle: user.displayName == null ? null : Text(user.email),
                ),
                const Divider(),
                BlocBuilder<SyncCubit, SyncState>(
                  builder: (BuildContext context, SyncState sync) => Column(
                    children: <Widget>[
                      ListTile(
                        leading: const Icon(Icons.sync),
                        title: Text(syncStatusLabel(sync)),
                        subtitle: sync.lastSyncedAt == null
                            ? null
                            : Text('Lần cuối: ${formatDateTime(sync.lastSyncedAt!.toLocal())}'),
                      ),
                      if (sync.errorMessage != null)
                        ListTile(
                          leading: Icon(Icons.error_outline,
                              color: Theme.of(context).colorScheme.error),
                          title: Text(
                            sync.errorMessage!,
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: FilledButton.icon(
                          key: const ValueKey<String>('sync_now'),
                          onPressed: sync.status == SyncStatus.syncing
                              ? null
                              : () => context.read<SyncCubit>().syncNow(),
                          icon: const Icon(Icons.sync),
                          label: const Text('Đồng bộ ngay'),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                ListTile(
                  key: const ValueKey<String>('logout'),
                  leading: Icon(Icons.logout, color: Theme.of(context).colorScheme.error),
                  title: Text(
                    'Đăng xuất',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  enabled: !auth.busy,
                  onTap: () => _confirmLogout(context),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}