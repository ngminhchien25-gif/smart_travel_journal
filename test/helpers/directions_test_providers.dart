import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:smart_travel_journal/features/directions/presentation/cubit/directions_cubit.dart';
import 'package:smart_travel_journal/features/directions/presentation/cubit/directions_state.dart';

class MockDirectionsCubit extends MockCubit<DirectionsState> implements DirectionsCubit {}

BlocProvider<StateStreamableSource<Object?>> directionsProvider({
  DirectionsState state = const DirectionsState(),
}) {
  final MockDirectionsCubit c = MockDirectionsCubit();
  whenListen(c, const Stream<DirectionsState>.empty(), initialState: state);
  return BlocProvider<DirectionsCubit>.value(value: c);
}