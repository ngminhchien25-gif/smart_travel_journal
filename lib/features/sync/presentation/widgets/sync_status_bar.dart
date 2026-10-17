import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/presentation/auth_routes.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../auth/presentation/cubit/auth_state.dart';
import '../cubit/sync_cubit.dart';
import '../cubit/sync_state.dart';
import '../sync_status_label.dart';

class SyncStatusBar extends StatelessWidget {
  const SyncStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      buildWhen: (AuthState p, AuthState c) => p.status != c.status,
      builder: (BuildContext context, AuthState auth) {
        switch (auth.status) {
          case AuthStatus.unknown:
            return const SizedBox.shrink();
          case AuthStatus.unauthenticated:
            return _Chip(
              key: const ValueKey<String>('sync_bar_login'),
              icon: const Icon(Icons.account_circle_outlined, size: 18),
              label: 'Đăng nhập để đồng bộ',
              onTap: () => openLoginScreen(context),
            );
          case AuthStatus.authenticated:
            return BlocBuilder<SyncCubit, SyncState>(
              builder: (BuildContext context, SyncState sync) => _Chip(
                key: const ValueKey<String>('sync_bar_status'),
                icon: _iconFor(context, sync),
                label: syncStatusLabel(sync),
                isError: sync.status == SyncStatus.failure,
                onTap: () => openAccountScreen(context),
              ),
            );
        }
      },
    );
  }

  Widget _iconFor(BuildContext context, SyncState s) {
    if (s.status == SyncStatus.syncing) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (s.status == SyncStatus.failure) {
      return Icon(Icons.sync_problem, size: 18,
          color: Theme.of(context).colorScheme.error);
    }
    if (s.pendingCount > 0) {
      return const Icon(Icons.cloud_upload_outlined, size: 18);
    }
    return Icon(
      s.lastSyncedAt == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
      size: 18,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isError = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
        child: ActionChip(
          avatar: icon,
          label: Text(
            label,
            style: isError
                ? TextStyle(color: Theme.of(context).colorScheme.error)
                : null,
          ),
          onPressed: onTap,
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}