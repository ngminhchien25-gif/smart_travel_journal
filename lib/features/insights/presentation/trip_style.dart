import 'package:flutter/material.dart';

String modeLabel(String mode) => switch (mode) {
      'walk' => 'Đi bộ',
      'bike' => 'Xe đạp',
      'bus' => 'Xe buýt',
      'motor' => 'Xe cơ giới',
      'motorbike' => 'Xe máy',
      'car' => 'Ô tô',
      _ => 'Di chuyển',
    };

IconData modeIcon(String mode) => switch (mode) {
      'walk' => Icons.directions_walk,
      'bike' => Icons.pedal_bike,
      'bus' => Icons.directions_bus,
      'motorbike' => Icons.two_wheeler,
      'car' => Icons.directions_car,
      'motor' => Icons.commute,
      _ => Icons.timeline,
    };

Color modeColor(String mode) => switch (mode) {
      'walk' => Colors.green,
      'bike' => Colors.teal,
      'bus' => Colors.orange,
      'motor' || 'motorbike' || 'car' => Colors.indigo,
      _ => Colors.grey,
    };