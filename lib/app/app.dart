import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../features/directions/presentation/cubit/directions_cubit.dart';
import '../core/di/injection_container.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/journey/presentation/bloc/journey_bloc.dart';
import '../features/journey/presentation/bloc/journey_event.dart';
import '../features/map_journal/presentation/cubit/location_cubit.dart';
import '../features/map_journal/presentation/screens/map_screen.dart';
import '../features/notes/domain/services/note_image_service.dart';
import '../features/notes/presentation/cubit/notes_cubit.dart';
import '../features/sync/presentation/cubit/sync_cubit.dart';
import 'auth_sync_coordinator.dart';
import 'theme/app_theme.dart';
import 'package:latlong2/latlong.dart';
import '../features/places/presentation/cubit/ai_places_cubit.dart';
class SmartTravelJournalApp extends StatelessWidget {
  const SmartTravelJournalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<NoteImageService>(
      create: (_) => sl<NoteImageService>(),
      child: MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<LocationCubit>(
            create: (_) => sl<LocationCubit>()..locate(),
          ),
          BlocProvider<AiPlacesCubit>(
            create: (_) =>
                sl<AiPlacesCubit>(param1: const LatLng(10.7769, 106.7009)),
          ),
          BlocProvider<NotesCubit>(
            create: (_) => sl<NotesCubit>()..load(),
          ),
          BlocProvider<JourneyBloc>(
            create: (_) =>
                sl<JourneyBloc>()..add(const JourneyRestoreRequested()),
          ),
          BlocProvider<AuthCubit>(
            lazy: false,
            create: (_) => sl<AuthCubit>()..start(),
          ),
          BlocProvider<SyncCubit>(
            lazy: false,
            create: (_) => sl<SyncCubit>()..start(),
          ),
          BlocProvider<DirectionsCubit>(
            create: (_) => sl<DirectionsCubit>(),
          ),
        ],
        child: MaterialApp(
          title: 'Diago',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: const AuthSyncCoordinator(child: MapScreen()),
        ),
      ),
    );
  }
}