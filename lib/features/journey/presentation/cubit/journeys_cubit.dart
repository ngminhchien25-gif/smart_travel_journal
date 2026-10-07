import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/journey.dart';
import '../../domain/usecases/get_journeys.dart';
import 'journeys_state.dart';

class JourneysCubit extends Cubit<JourneysState> {
  JourneysCubit({
    required GetJourneys getJourneys,
    required DeleteJourney deleteJourney,
  })  : _getJourneys = getJourneys,
        _deleteJourney = deleteJourney,
        super(const JourneysState());

  final GetJourneys _getJourneys;
  final DeleteJourney _deleteJourney;

  Future<void> load() async {
    emit(state.copyWith(status: JourneysStatus.loading, clearError: true));
    final result = await _getJourneys(const NoJourneyParams());
    result.fold(
      (f) => emit(state.copyWith(
        status: JourneysStatus.failure,
        errorMessage: f.message,
      )),
      (List<Journey> list) => emit(state.copyWith(
        status: JourneysStatus.success,
        journeys: list,
      )),
    );
  }

  Future<String?> delete(String id) async {
    final result = await _deleteJourney(id);
    return result.fold<String?>(
      (f) => f.message,
      (_) {
        emit(state.copyWith(
          journeys: state.journeys.where((Journey j) => j.id != id).toList(),
        ));
        return null;
      },
    );
  }
}