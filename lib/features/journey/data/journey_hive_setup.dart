import 'package:hive/hive.dart';

import 'journey_boxes.dart';
import 'models/journey_model.dart';
import 'models/journey_model_adapters.dart';
import 'models/track_point_model.dart';

Future<({Box<JourneyModel> journeys, Box<TrackPointModel> track})>
    openJourneyBoxes() async {
  if (!Hive.isAdapterRegistered(JourneyBoxes.trackPointTypeId)) {
    Hive.registerAdapter(TrackPointModelAdapter());
  }
  if (!Hive.isAdapterRegistered(JourneyBoxes.journeyTypeId)) {
    Hive.registerAdapter(JourneyModelAdapter());
  }
  return (
    journeys: await Hive.openBox<JourneyModel>(JourneyBoxes.journeys),
    track: await Hive.openBox<TrackPointModel>(JourneyBoxes.activeTrack),
  );
}