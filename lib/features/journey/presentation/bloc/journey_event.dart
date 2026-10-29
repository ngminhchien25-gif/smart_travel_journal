import 'package:equatable/equatable.dart';

import '../../domain/entities/track_point.dart';

sealed class JourneyEvent extends Equatable {
  const JourneyEvent();

  @override
  List<Object?> get props => <Object?>[];
}

class JourneyRestoreRequested extends JourneyEvent {
  const JourneyRestoreRequested();
}

class JourneyStartRequested extends JourneyEvent {
  const JourneyStartRequested({this.name});

  final String? name;

  @override
  List<Object?> get props => <Object?>[name];
}

class JourneyStopRequested extends JourneyEvent {
  const JourneyStopRequested();
}
class JourneyPointReceived extends JourneyEvent {
  const JourneyPointReceived(this.journeyId, this.point);

  final String journeyId;
  final TrackPoint point;

  @override
  List<Object?> get props => <Object?>[journeyId, point];
}

class JourneyTrackingFailed extends JourneyEvent {
  const JourneyTrackingFailed(this.message);

  final String message;

  @override
  List<Object?> get props => <Object?>[message];
}
class JourneyModeSelected extends JourneyEvent {
  const JourneyModeSelected(this.mode);

  final String mode;

  @override
  List<Object?> get props => <Object?>[mode];
}