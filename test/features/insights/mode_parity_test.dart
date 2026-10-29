import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/mode_features.dart';
import 'package:smart_travel_journal/features/insights/domain/mode_tree_data.dart';

const String fixturePath = 'test/fixtures/mode_parity.json';

List<double> doubles(dynamic l) =>
    <double>[for (final dynamic e in l as List<dynamic>) (e as num).toDouble()];

List<int> ints(dynamic l) =>
    <int>[for (final dynamic e in l as List<dynamic>) e as int];

void main() {
  final bool hasFixture = File(fixturePath).existsSync();
  final String? skip = hasFixture ? null : 'Chạy "python make_fixture.py" trong thư mục ml trước';

  Map<String, dynamic> load() =>
      jsonDecode(File(fixturePath).readAsStringSync()) as Map<String, dynamic>;

  test('tên và thứ tự đặc trưng, tên nhóm: Dart khớp tệp cây do Python sinh ra', () {
    expect(kModeFeatureNames, kModeFeatureOrder);
    expect(kModeClasses, <String>['walk', 'bike', 'bus', 'motor']);
  });

  test('cây đi kèm app hợp lệ: mảng cùng độ dài, chỉ số nút trong phạm vi, luôn đi tới lá', () {
    final int n = kTreeFeature.length;
    expect(kTreeProba.length, n * kModeClasses.length);
    expect(<int>[kTreeThreshold.length, kTreeLeft.length, kTreeRight.length, kTreeClass.length],
        everyElement(n));
    for (int i = 0; i < n; i++) {
      if (kTreeFeature[i] == -1) continue;
      expect(kTreeFeature[i], inInclusiveRange(0, kModeFeatureNames.length - 1));
      expect(kTreeLeft[i], inExclusiveRange(i, n));
      expect(kTreeRight[i], inExclusiveRange(i, n));
    }
    for (final int c in kTreeClass) {
      expect(c, inInclusiveRange(0, kModeClasses.length - 1));
    }
  });

  test('đặc trưng tính bằng Dart khớp Python trên mọi cửa sổ', () {
    final Map<String, dynamic> fx = load();
    expect(doubles(<dynamic>[]), isEmpty);
    expect((fx['feature_names'] as List<dynamic>).cast<String>(), kModeFeatureOrder);

    int checked = 0;
    for (final dynamic w in fx['windows'] as List<dynamic>) {
      final Map<String, dynamic> win = w as Map<String, dynamic>;
      final List<double> expected = doubles(win['features']);
      final List<double>? got =
          motionFeatures(doubles(win['lat']), doubles(win['lon']), doubles(win['t']));

      expect(got, isNotNull);
      for (int i = 0; i < expected.length; i++) {
        expect(got![i], closeTo(expected[i], 1e-6 + expected[i].abs() * 1e-9),
            reason: '${kModeFeatureOrder[i]} (cửa sổ $checked)');
      }
      checked++;
    }
    expect(checked, greaterThan(100));
  }, skip: skip);

  test('cây trong Dart cho cùng nhóm với scikit-learn trên mọi cửa sổ', () {
    final Map<String, dynamic> fx = load();
    final Map<String, dynamic> t = fx['tree'] as Map<String, dynamic>;
    final DecisionTree tree = DecisionTree(
      feature: ints(t['feature']),
      threshold: doubles(t['threshold']),
      left: ints(t['left']),
      right: ints(t['right']),
      klass: ints(t['klass']),
      proba: <double>[
        for (final dynamic row in t['proba'] as List<dynamic>) ...doubles(row),
      ],
    );

    for (final dynamic w in fx['windows'] as List<dynamic>) {
      final Map<String, dynamic> win = w as Map<String, dynamic>;
      final List<double> f =
          motionFeatures(doubles(win['lat']), doubles(win['lon']), doubles(win['t']))!;
      expect(tree.predict(f), win['predicted']);
      final List<double> p = tree.predictProba(f);
      final List<double> pe = doubles(win['proba']);
      for (int i = 0; i < pe.length; i++) {
        expect(p[i], closeTo(pe[i], 1e-9));
      }
    }
  }, skip: skip);
}