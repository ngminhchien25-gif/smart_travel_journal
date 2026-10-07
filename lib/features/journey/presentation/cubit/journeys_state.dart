import 'package:equatable/equatable.dart';

import '../../domain/entities/journey.dart';

enum JourneysStatus { loading, success, failure }

class JourneysState extends Equatable {
  const JourneysState({
    this.status = JourneysStatus.loading,
    this.journeys = const <Journey>[],
    this.errorMessage,
  });

  final JourneysStatus status;
  final List<Journey> journeys;
  final String? errorMessage;

  JourneysState copyWith({
    JourneysStatus? status,
    List<Journey>? journeys,
    String? errorMessage,
    bool clearError = false,
  }) {
    return JourneysState(
      status: status ?? this.status,
      journeys: journeys ?? this.journeys,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => <Object?>[status, journeys, errorMessage];
}