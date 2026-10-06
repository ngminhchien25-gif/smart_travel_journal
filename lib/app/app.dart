import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/di/injection_container.dart';
import '../features/journey/presentation/bloc/journey_bloc.dart';
import '../features/journey/presentation/bloc/journey_event.dart';
import '../features/map_journal/presentation/cubit/location_cubit.dart';
import '../features/map_journal/presentation/screens/map_screen.dart';
import '../features/notes/domain/services/note_image_service.dart';
import '../features/notes/presentation/cubit/notes_cubit.dart';
import 'theme/app_theme.dart';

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
          BlocProvider<NotesCubit>(
            create: (_) => sl<NotesCubit>()..load(),
          ),
          BlocProvider<JourneyBloc>(
            create: (_) =>
                sl<JourneyBloc>()..add(const JourneyRestoreRequested()),
          ),
        ],
        child: MaterialApp(
          title: 'Diago',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: const MapScreen(),
        ),
      ),
    );
  }
}