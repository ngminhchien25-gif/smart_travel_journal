import 'package:hive/hive.dart';

import 'models/interaction_model.dart';
import 'models/interaction_model_adapter.dart';
import 'recommendation_boxes.dart';

Future<Box<InteractionModel>> openInteractionsBox() async {
  if (!Hive.isAdapterRegistered(RecommendationBoxes.interactionTypeId)) {
    Hive.registerAdapter(InteractionModelAdapter());
  }
  return Hive.openBox<InteractionModel>(RecommendationBoxes.interactions);
}