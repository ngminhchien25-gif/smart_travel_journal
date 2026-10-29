import 'dart:math' as math;

import 'mode_classifier.dart';

const double _probaFloor = 1e-3;

const int kMaxWindowGapMs = 150000;

List<int> viterbiSmooth(List<List<double>> proba, {double stay = 0.95}) {
  final int steps = proba.length;
  if (steps == 0) return const <int>[];
  final int n = proba.first.length;
  if (n < 2) return List<int>.filled(steps, 0);

  final double logStay = math.log(stay);
  final double logSwitch = math.log((1 - stay) / (n - 1));
  double emit(int s, int c) =>
      math.log(math.min(1.0, math.max(_probaFloor, proba[s][c])));

  final List<List<double>> dp = <List<double>>[
    for (int s = 0; s < steps; s++) List<double>.filled(n, 0),
  ];
  final List<List<int>> back = <List<int>>[
    for (int s = 0; s < steps; s++) List<int>.filled(n, 0),
  ];
  for (int c = 0; c < n; c++) {
    dp[0][c] = emit(0, c);
  }
  for (int s = 1; s < steps; s++) {
    for (int c = 0; c < n; c++) {
      double best = double.negativeInfinity;
      int arg = 0;
      for (int p = 0; p < n; p++) {
        final double v = dp[s - 1][p] + (p == c ? logStay : logSwitch);
        if (v > best) {
          best = v;
          arg = p;
        }
      }
      dp[s][c] = best + emit(s, c);
      back[s][c] = arg;
    }
  }

  final List<int> path = List<int>.filled(steps, 0);
  double best = double.negativeInfinity;
  for (int c = 0; c < n; c++) {
    if (dp[steps - 1][c] > best) {
      best = dp[steps - 1][c];
      path[steps - 1] = c;
    }
  }
  for (int s = steps - 2; s >= 0; s--) {
    path[s] = back[s + 1][path[s + 1]];
  }
  return path;
}

List<ModeWindow> smoothWindows(
  List<ModeWindow> windows,
  ModeClassifier classifier, {
  double stay = 0.95,
}) {
  if (windows.length < 2) return windows;
  final List<ModeWindow> out = <ModeWindow>[];
  int s = 0;
  while (s < windows.length) {
    int e = s + 1;
    while (e < windows.length &&
        windows[e].startMs - windows[e - 1].startMs <= kMaxWindowGapMs) {
      e++;
    }
    final List<ModeWindow> seq = windows.sublist(s, e);
    final List<int> path = viterbiSmooth(
      <List<double>>[for (final ModeWindow w in seq) w.proba],
      stay: stay,
    );
    for (int i = 0; i < seq.length; i++) {
      out.add(seq[i].withMode(classifier.classes[path[i]]));
    }
    s = e;
  }
  return out;
}