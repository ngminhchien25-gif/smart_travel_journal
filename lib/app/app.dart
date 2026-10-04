import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/di/injection_container.dart';
import '../features/map_journal/presentation/cubit/location_cubit.dart';
import '../features/map_journal/presentation/screens/map_screen.dart';
import 'theme/app_theme.dart';

class SmartTravelJournalApp extends StatelessWidget {
  const SmartTravelJournalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<LocationCubit>(
          create: (_) => sl<LocationCubit>()..locate(),
        ),
      ],
      child: MaterialApp(
        title: 'Nhật ký hành trình',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const MapScreen(),
      ),
    );
  }
}