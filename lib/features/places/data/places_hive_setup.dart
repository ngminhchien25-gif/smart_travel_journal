import 'package:hive/hive.dart';

import 'models/place_model.dart';
import 'places_boxes.dart';

Future<({Box<PlaceModel> places, Box<int> areas, Box<String> ai})>
    openPlacesBoxes() async {
  if (!Hive.isAdapterRegistered(PlacesBoxes.placeTypeId)) {
    Hive.registerAdapter(PlaceModelAdapter());
  }
  return (
    places: await Hive.openBox<PlaceModel>(PlacesBoxes.places),
    areas: await Hive.openBox<int>(PlacesBoxes.areas),
    ai: await Hive.openBox<String>(PlacesBoxes.aiSuggestions),
  );
}