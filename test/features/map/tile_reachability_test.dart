@Tags(<String>['network'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

const String _userAgent = 'vn.edu.hcmunre.smart_travel_journal';

/// Đổi (lat, lng, zoom) sang chỉ số ô z/x/y theo lược đồ Web Mercator (EPSG:3857).
({int x, int y}) tileOf(double lat, double lng, int z) {
  final double n = math.pow(2, z).toDouble();
  final double latRad = lat * math.pi / 180;
  final int x = ((lng + 180) / 360 * n).floor();
  final int y =
      ((1 - math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
              2 *
              n)
          .floor();
  return (x: x, y: y);
}

Future<int> fetchStatus(String url) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final HttpClientRequest req = await client.getUrl(Uri.parse(url));
    req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
    final HttpClientResponse res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  } finally {
    client.close(force: true);
  }
}

void main() {
  // TP.HCM, cùng toạ độ fallback của MapScreen.
  final ({int x, int y}) t = tileOf(10.7769, 106.7009, 16);

  final Map<String, String> providers = <String, String>{
    'OSM': 'https://tile.openstreetmap.org/16/${t.x}/${t.y}.png',
    'CARTO Voyager':
        'https://a.basemaps.cartocdn.com/rastertiles/voyager/16/${t.x}/${t.y}.png',
  };

  providers.forEach((String name, String url) {
    test('Tile $name trả về 200', () async {
      final int status = await fetchStatus(url);
      // 403/429 = bị chặn/rate-limit, exception = mất mạng/DNS.
      expect(status, 200, reason: '$name trả $status cho $url');
    }, timeout: const Timeout(Duration(seconds: 20)));
  });
}