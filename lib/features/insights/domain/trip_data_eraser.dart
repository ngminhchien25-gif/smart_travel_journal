import '../../../core/utils/either_x.dart';
import '../../journey/domain/entities/journey.dart';
import '../../journey/domain/usecases/get_journeys.dart';

abstract class TripDataEraser {
  Future<void> erase(String journeyId);

  Future<int> eraseOrphans(Set<String> liveJourneyIds);
}

Future<int> purgeOrphanTripData({
  required GetJourneys getJourneys,
  required GetActiveJourney getActiveJourney,
  required TripDataEraser eraser,
}) async {
  final List<Journey>? finished = (await getJourneys(const NoJourneyParams()))
      .rightOrNull;
  final active = await getActiveJourney(const NoJourneyParams());
  if (finished == null || active.isLeft()) return 0;

  final Journey? recording = active.rightOrNull;
  final Set<String> live = <String>{
    for (final Journey j in finished) j.id,
    if (recording != null) recording.id,
  };
  return eraser.eraseOrphans(live);
}
