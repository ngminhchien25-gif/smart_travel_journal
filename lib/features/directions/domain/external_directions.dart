import 'package:latlong2/latlong.dart';

import 'entities/route_info.dart';

Uri googleMapsDirectionsUri(
  LatLng destination, {
  TravelMode mode = TravelMode.walking,
}) {
  return Uri.https('www.google.com', '/maps/dir/', <String, String>{
    'api': '1',
    'destination': '${destination.latitude.toStringAsFixed(6)},'
        '${destination.longitude.toStringAsFixed(6)}',
    'travelmode': switch (mode) {
      TravelMode.walking => 'walking',
      TravelMode.motorbike => 'two-wheeler',
      TravelMode.driving => 'driving',
    },
  });
}