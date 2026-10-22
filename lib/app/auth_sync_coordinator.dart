import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/auth/presentation/auth_routes.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/auth/presentation/cubit/auth_state.dart';
import '../features/notes/presentation/cubit/notes_cubit.dart';
import '../features/notes/presentation/cubit/notes_state.dart';
import '../features/sync/presentation/cubit/sync_cubit.dart';
import '../features/sync/presentation/cubit/sync_state.dart';

class AuthSyncCoordinator extends StatelessWidget {
  const AuthSyncCoordinator({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: <BlocListener<dynamic, dynamic>>[
        BlocListener<AuthCubit, AuthState>(
          listenWhen: (AuthState p, AuthState c) => p.status != c.status,
          listener: (BuildContext context, AuthState s) {
            if (kDebugMode) debugPrint('[sync] AuthCubit đổi trạng thái: ${s.status.name}');
            context
                .read<SyncCubit>()
                .setSignedIn(s.status == AuthStatus.authenticated);
            if (s.status == AuthStatus.unauthenticated) {
              context.read<NotesCubit>().load();
            }
          },
        ),
        BlocListener<AuthCubit, AuthState>(
          listenWhen: (AuthState p, AuthState c) =>
              c.sessionExpired && !p.sessionExpired,
          listener: (BuildContext context, AuthState s) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                content: const Text('Phiên đăng nhập đã hết hạn'),
                action: SnackBarAction(
                  label: 'Đăng nhập',
                  onPressed: () => openLoginScreen(context),
                ),
              ));
          },
        ),
        BlocListener<SyncCubit, SyncState>(
          listenWhen: (SyncState p, SyncState c) =>
              p.dataRevision != c.dataRevision,
          listener: (BuildContext context, SyncState s) =>
              context.read<NotesCubit>().load(),
        ),
        BlocListener<NotesCubit, NotesState>(
          listenWhen: (NotesState p, NotesState c) => p.notes != c.notes,
          listener: (BuildContext context, NotesState s) {
            final SyncCubit sync = context.read<SyncCubit>();
            sync.refreshPending();
            sync.requestSync();
          },
        ),
      ],
      child: child,
    );
  }
}