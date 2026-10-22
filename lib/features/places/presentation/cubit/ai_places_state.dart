import 'package:equatable/equatable.dart';

import '../../domain/entities/ai_suggestion.dart';

enum AiPlacesStatus { idle, loading, success, failure }

class AiPlacesState extends Equatable {
  const AiPlacesState({
    this.status = AiPlacesStatus.idle,
    this.items = const <AiSuggestion>[],
    this.radiusM = 1000,
    this.errorMessage,
    this.expandedFromM,
  });

  final AiPlacesStatus status;
  final List<AiSuggestion> items;

  final double radiusM;
  final String? errorMessage;

  final double? expandedFromM;

  AiPlacesState copyWith({
    AiPlacesStatus? status,
    List<AiSuggestion>? items,
    double? radiusM,
    String? errorMessage,
    double? expandedFromM,
    bool clearError = false,
  }) {
    return AiPlacesState(
      status: status ?? this.status,
      items: items ?? this.items,
      radiusM: radiusM ?? this.radiusM,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      expandedFromM: expandedFromM ?? this.expandedFromM,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[status, items, radiusM, errorMessage, expandedFromM];
}