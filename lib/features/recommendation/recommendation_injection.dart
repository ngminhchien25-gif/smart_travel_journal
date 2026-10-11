import 'package:get_it/get_it.dart';

import 'data/datasources/interaction_local_data_source.dart';
import 'data/recommendation_hive_setup.dart';
import 'data/repositories/recommendation_feedback_repository_impl.dart';
import 'domain/repositories/recommendation_feedback_repository.dart';
import 'domain/usecases/dismiss_recommendation.dart';
import 'domain/usecases/get_recommendations.dart';
import 'presentation/cubit/recommendation_cubit.dart';

Future<void> initRecommendation(GetIt sl) async {
  final box = await openInteractionsBox();

  sl
    ..registerLazySingleton<InteractionLocalDataSource>(
      () => InteractionLocalDataSourceImpl(box),
    )
    ..registerLazySingleton<RecommendationFeedbackRepository>(
      () => RecommendationFeedbackRepositoryImpl(sl()),
    )
    ..registerLazySingleton(() => GetRecommendations(sl(), sl()))
    ..registerLazySingleton(() => DismissRecommendation(sl()))
    ..registerFactory(() => RecommendationCubit(
          getRecommendations: sl(),
          dismissRecommendation: sl(),
        ));
}