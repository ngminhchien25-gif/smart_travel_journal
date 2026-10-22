import 'package:flutter/material.dart';

import '../domain/entities/route_info.dart';

String formatTravelDuration(double seconds) {
  final int minutes = (seconds / 60).round();
  if (minutes < 1) return 'dưới 1 phút';
  if (minutes < 60) return '$minutes phút';
  final int h = minutes ~/ 60;
  final int m = minutes % 60;
  return m == 0 ? '$h giờ' : '$h giờ $m phút';
}

String travelModeLabel(TravelMode m) => switch (m) {
      TravelMode.walking => 'Đi bộ',
      TravelMode.motorbike => 'Xe máy',
      TravelMode.driving => 'Ô tô',
    };

IconData travelModeIcon(TravelMode m) => switch (m) {
      TravelMode.walking => Icons.directions_walk,
      TravelMode.motorbike => Icons.two_wheeler,
      TravelMode.driving => Icons.directions_car,
    };