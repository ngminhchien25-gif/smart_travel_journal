import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/mode_smoothing.dart';

const ModeClassifier toy = ModeClassifier(
  DecisionTree(
    feature: <int>[2, -1, -1],
    threshold: <double>[2.0, -2.0, -2.0],
    left: <int>[1, -1, -1],
    right: <int>[2, -1, -1],
    klass: <int>[0, 0, 3],
    proba: <double>[0.25, 0.25, 0.25, 0.25, 1, 0, 0, 0, 0, 0, 0, 1],
  ),
  <String>['walk', 'bike', 'bus', 'motor'],
);

const List<double> walk = <double>[0.97, 0.01, 0.01, 0.01];
const List<double> bike = <double>[0.01, 0.97, 0.01, 0.01];
const List<double> motor = <double>[0.01, 0.01, 0.01, 0.97];
const List<double> weakBike = <double>[0.4, 0.5, 0.05, 0.05];

ModeWindow win(int startMs, List<double> p) => ModeWindow(
      startMs: startMs,
      endMs: startMs + 50000,
      mode: 'x',
      features: const <double>[],
      proba: p,
    );

void main() {
  group('viterbiSmooth', () {
    test('chuỗi rỗng: trả về rỗng', () {
      expect(viterbiSmooth(const <List<double>>[]), isEmpty);
    });

    test('một cửa sổ lệch yếu giữa chuỗi đồng nhất bị làm mượt', () {
      final List<int> path =
          viterbiSmooth(<List<double>>[walk, walk, weakBike, walk, walk]);

      expect(path, <int>[0, 0, 0, 0, 0]);
    });

    test('đổi phương tiện kéo dài thì được giữ', () {
      final List<int> path = viterbiSmooth(
        <List<double>>[walk, walk, walk, walk, motor, motor, motor, motor],
      );

      expect(path, <int>[0, 0, 0, 0, 3, 3, 3, 3]);
    });

    test('đoạn lệch chắc chắn kéo dài 3 cửa sổ được giữ', () {
      final List<int> path =
          viterbiSmooth(<List<double>>[walk, walk, bike, bike, bike, walk, walk]);

      expect(path, <int>[0, 0, 1, 1, 1, 0, 0]);
    });
  });

  group('smoothWindows', () {
    test('cửa sổ liền mạch được làm mượt cùng nhau', () {
      final List<ModeWindow> out = smoothWindows(<ModeWindow>[
        win(0, walk),
        win(60000, walk),
        win(120000, walk),
        win(180000, weakBike),
        win(240000, walk),
      ], toy);

      expect(out.map((ModeWindow w) => w.mode), everyElement('walk'));
    });

    test('hai chuỗi cách nhau quá 150 giây không ảnh hưởng nhau', () {
      final List<ModeWindow> out = smoothWindows(<ModeWindow>[
        win(0, walk),
        win(60000, walk),
        win(120000, walk),
        win(1000000, weakBike), // chuỗi riêng, một cửa sổ: không có gì để làm mượt
      ], toy);

      expect(out.last.mode, 'bike');
      expect(out.take(3).map((ModeWindow w) => w.mode), everyElement('walk'));
    });
  });
}