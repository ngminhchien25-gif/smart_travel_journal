import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

enum TravelMode { walking, motorbike, driving }

class RouteInfo extends Equatable {
  const RouteInfo({
    required this.points,
    required this.distanceM,
    required this.durationS,
  });

  final List<LatLng> points;
  final double distanceM;
  final double durationS;

  @override
  List<Object?> get props => <Object?>[points, distanceM, durationS];
}