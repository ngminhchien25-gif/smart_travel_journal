import 'package:equatable/equatable.dart';

import '../../domain/entities/recommendation.dart';

enum RecommendationStatus { loading, success, failure }

class RecommendationState extends Equatable {
  const RecommendationState({
    this.status = RecommendationStatus.loading,
    this.items = const <Recommendation>[],
    this.radiusM = 2000,
    this.errorMessage,
  });

  final RecommendationStatus status;
  final List<Recommendation> items;
  final double radiusM;
  final String? errorMessage;

  RecommendationState copyWith({
    RecommendationStatus? status,
    List<Recommendation>? items,
    double? radiusM,
    String? errorMessage,
    bool clearError = false,
  }) {
    return RecommendationState(
      status: status ?? this.status,
      items: items ?? this.items,
      radiusM: radiusM ?? this.radiusM,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => <Object?>[status, items, radiusM, errorMessage];
}