import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../journey/domain/entities/track_point.dart';
import 'mode_features.dart';
import 'mode_tree_data.dart';

class DecisionTree {
  const DecisionTree({
    required this.feature,
    required this.threshold,
    required this.left,
    required this.right,
    required this.klass,
    required this.proba,
  });

  final List<int> feature;
  final List<double> threshold;
  final List<int> left;
  final List<int> right;
  final List<int> klass;

  final List<double> proba;

  int get classCount => proba.length ~/ feature.length;

  static final Float32List _f32 = Float32List(1);

  static double _toFloat32(double v) {
    _f32[0] = v;
    return _f32[0];
  }

  int _leaf(List<double> x) {
    int node = 0;
    int steps = 0;
    while (feature[node] != -1) {
      if (++steps > feature.length) {
        throw StateError('Cây quyết định bị lặp vô hạn');
      }
      final double v = _toFloat32(x[feature[node]]);
      node = v <= threshold[node] ? left[node] : right[node];
    }
    return node;
  }

  int predict(List<double> x) => klass[_leaf(x)];

  List<double> predictProba(List<double> x) {
    final int leaf = _leaf(x);
    final int n = classCount;
    return <double>[for (int c = 0; c < n; c++) proba[leaf * n + c]];
  }
}

class ModeClassifier {
  const ModeClassifier(this.tree, this.classes);

  static const ModeClassifier bundled = ModeClassifier(
    DecisionTree(
      feature: kTreeFeature,
      threshold: kTreeThreshold,
      left: kTreeLeft,
      right: kTreeRight,
      klass: kTreeClass,
      proba: kTreeProba,
    ),
    kModeClasses,
  );

  final DecisionTree tree;
  final List<String> classes;

  String predict(List<double> features) => classes[tree.predict(features)];

  List<double> predictProba(List<double> features) =>
      tree.predictProba(features);
}

class ModeWindow extends Equatable {
  const ModeWindow({
    required this.startMs,
    required this.endMs,
    required this.mode,
    required this.features,
    required this.proba,
  });

  final int startMs;
  final int endMs;
  final String mode;
  final List<double> features;

  final List<double> proba;

  ModeWindow withMode(String newMode) => ModeWindow(
        startMs: startMs,
        endMs: endMs,
        mode: newMode,
        features: features,
        proba: proba,
      );

  @override
  List<Object?> get props =>
      <Object?>[startMs, endMs, mode, features, proba];
}

List<ModeWindow> classifyTrack(
  List<TrackPoint> points,
  ModeClassifier classifier, {
  double windowSec = 60,
}) {
  if (points.isEmpty) return const <ModeWindow>[];
  final List<TrackPoint> pts = List<TrackPoint>.of(points)
    ..sort((TrackPoint a, TrackPoint b) => a.timestamp.compareTo(b.timestamp));
  final List<double> t = <double>[
    for (final TrackPoint p in pts) p.timestamp.millisecondsSinceEpoch / 1000.0,
  ];
  final double t0 = t.first;

  final List<ModeWindow> out = <ModeWindow>[];
  int s = 0;
  while (s < pts.length) {
    final int bin = ((t[s] - t0) / windowSec).floor();
    int e = s + 1;
    while (e < pts.length && ((t[e] - t0) / windowSec).floor() == bin) {
      e++;
    }
    if (t[e - 1] - t[s] >= 0.5 * windowSec) {
      final List<double>? f = motionFeaturesOf(pts.sublist(s, e));
      if (f != null) {
        out.add(ModeWindow(
          startMs: pts[s].timestamp.millisecondsSinceEpoch,
          endMs: pts[e - 1].timestamp.millisecondsSinceEpoch,
          mode: classifier.predict(f),
          features: f,
          proba: classifier.predictProba(f),
        ));
      }
    }
    s = e;
  }
  return out;
}