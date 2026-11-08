import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/period_stats.dart';
import '../../domain/stay_namer.dart';

enum WeeklySummaryStatus { loading, ready, failure }

class WeeklySummaryState extends Equatable {
  const WeeklySummaryState({
    this.status = WeeklySummaryStatus.loading,
    this.period = StatsPeriod.days7,
    this.stats = const PeriodStats(),
    this.names = const <LatLng, NamedPlace>{},
    this.tripsWithoutData = 0,
    this.message,
  });

  final WeeklySummaryStatus status;
  final StatsPeriod period;
  final PeriodStats stats;

  final Map<LatLng, NamedPlace> names;

  final int tripsWithoutData;
  final String? message;

  WeeklySummaryState copyWith({
    WeeklySummaryStatus? status,
    StatsPeriod? period,
    PeriodStats? stats,
    Map<LatLng, NamedPlace>? names,
    int? tripsWithoutData,
    String? message,
    bool clearMessage = false,
  }) => WeeklySummaryState(
    status: status ?? this.status,
    period: period ?? this.period,
    stats: stats ?? this.stats,
    names: names ?? this.names,
    tripsWithoutData: tripsWithoutData ?? this.tripsWithoutData,
    message: clearMessage ? null : (message ?? this.message),
  );

  @override
  List<Object?> get props => <Object?>[
    status,
    period,
    stats,
    names,
    tripsWithoutData,
    message,
  ];
}
