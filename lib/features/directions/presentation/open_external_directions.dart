import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/entities/route_info.dart';
import '../domain/external_directions.dart';

Future<void> openExternalDirections(
  BuildContext context,
  LatLng destination,
  TravelMode mode,
) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  bool opened = false;
  try {
    opened = await launchUrl(
      googleMapsDirectionsUri(destination, mode: mode),
      mode: LaunchMode.externalApplication,
    );
  } on Exception {
    opened = false;
  }
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Không mở được ứng dụng bản đồ')),
    );
  }
}