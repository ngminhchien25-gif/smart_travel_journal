import 'dart:math' as math;

import '../../journey/domain/entities/track_point.dart';

const List<String> kModeFeatureOrder = <String>[
  'v_mean', 'v_median', 'v_p85', 'v_max', 'v_std',
  'a_abs_mean', 'a_std', 'heading_rate', 'stop_ratio', 'sinuosity',
];

const double _earthR = 6371000.0;
const double _maxSpeed = 70.0; // m/s
const double _stopSpeed = 0.5; // m/s
const double _movingSpeed = 1.0; // m/s
const int _minPoints = 6;

double _rad(double deg) => deg * math.pi / 180.0;

double _haversine(double lat1, double lon1, double lat2, double lon2) {
  final double p1 = _rad(lat1);
  final double p2 = _rad(lat2);
  final double s1 = math.sin((p2 - p1) / 2);
  final double s2 = math.sin(_rad(lon2 - lon1) / 2);
  final double a = s1 * s1 + math.cos(p1) * math.cos(p2) * s2 * s2;
  return 2 * _earthR * math.asin(math.sqrt(a));
}

double _bearing(double lat1, double lon1, double lat2, double lon2) {
  final double p1 = _rad(lat1);
  final double p2 = _rad(lat2);
  final double dl = _rad(lon2 - lon1);
  final double y = math.sin(dl) * math.cos(p2);
  final double x =
      math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl);
  return math.atan2(y, x) * 180.0 / math.pi;
}

double _mean(List<double> x) {
  double s = 0;
  for (final double e in x) {
    s += e;
  }
  return s / x.length;
}

double _std(List<double> x) {
  final double mu = _mean(x);
  double s = 0;
  for (final double e in x) {
    s += (e - mu) * (e - mu);
  }
  return math.sqrt(s / x.length);
}

double _percentile(List<double> x, double q) {
  final List<double> s = List<double>.of(x)..sort();
  final double idx = q / 100.0 * (s.length - 1);
  final int lo = idx.floor();
  final int hi = idx.ceil();
  return s[lo] + (s[hi] - s[lo]) * (idx - lo);
}

List<double>? motionFeatures(List<double> lat, List<double> lon, List<double> t) {
  final int n = t.length;
  if (n < _minPoints) return null;

  final List<double> dt = <double>[];
  final List<double> d = <double>[];
  final List<double> brg = <double>[];
  final List<double> v = <double>[];
  for (int i = 0; i < n - 1; i++) {
    final double step = t[i + 1] - t[i];
    if (step <= 0) continue;
    final double dist = _haversine(lat[i], lon[i], lat[i + 1], lon[i + 1]);
    final double speed = dist / step;
    if (speed >= _maxSpeed) continue;
    dt.add(step);
    d.add(dist);
    brg.add(_bearing(lat[i], lon[i], lat[i + 1], lon[i + 1]));
    v.add(speed);
  }
  final int m = v.length;
  if (m < 4) return null;

  final List<double> a = <double>[];
  double headSum = 0;
  int headN = 0;
  for (int i = 0; i < m - 1; i++) {
    final double mid = (dt[i + 1] + dt[i]) / 2.0;
    a.add((v[i + 1] - v[i]) / mid);
    final double turn = ((brg[i + 1] - brg[i] + 180.0) % 360.0 - 180.0).abs() / mid;
    if (v[i + 1] > _movingSpeed && v[i] > _movingSpeed) {
      headSum += turn;
      headN++;
    }
  }

  double path = 0;
  for (final double e in d) {
    path += e;
  }
  final double straight =
      _haversine(lat.first, lon.first, lat.last, lon.last);
  int stopped = 0;
  for (final double e in v) {
    if (e < _stopSpeed) stopped++;
  }
  double vMax = v.first;
  for (final double e in v) {
    if (e > vMax) vMax = e;
  }

  return <double>[
    _mean(v),
    _percentile(v, 50),
    _percentile(v, 85),
    vMax,
    _std(v),
    _mean(<double>[for (final double e in a) e.abs()]),
    _std(a),
    headN == 0 ? 0.0 : headSum / headN,
    stopped / m,
    math.min(path / math.max(straight, 1.0), 10.0),
  ];
}

List<double>? motionFeaturesOf(List<TrackPoint> points) => motionFeatures(
      <double>[for (final TrackPoint p in points) p.position.latitude],
      <double>[for (final TrackPoint p in points) p.position.longitude],
      <double>[
        for (final TrackPoint p in points)
          p.timestamp.millisecondsSinceEpoch / 1000.0,
      ],
    );