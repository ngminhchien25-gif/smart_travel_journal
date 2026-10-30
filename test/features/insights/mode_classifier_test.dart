import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/mode_classifier.dart';
import 'package:smart_travel_journal/features/insights/domain/mode_features.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

const DecisionTree toyTree = DecisionTree(
  feature: <int>[2, -1, -1],
  threshold: <double>[2.0, -2.0, -2.0],
  left: <int>[1, -1, -1],
  right: <int>[2, -1, -1],
  klass: <int>[0, 0, 3],
  proba: <double>[0.25, 0.25, 0.25, 0.25, 1, 0, 0, 0, 0, 0, 0, 1],
);
const ModeClassifier toy = ModeClassifier(toyTree, <String>[
  'walk',
  'bike',
  'bus',
  'motor',
]);

List<TrackPoint> track({
  required double speed,
  required int count,
  double stepSec = 5,
  int startSec = 0,
}) => <TrackPoint>[
  for (int i = 0; i < count; i++)
    TrackPoint(
      position: LatLng(10.0 + speed * stepSec * i / 111320.0, 106.7),
      accuracyM: 5,
      timestamp: DateTime.utc(
        2026,
        10,
        26,
        8,
      ).add(Duration(milliseconds: ((startSec + i * stepSec) * 1000).round())),
    ),
];

void main() {
  group('motionFeatures', () {
    test(
      'đi thẳng đều: tốc độ đúng, không gia tốc, không đổi hướng, không dừng',
      () {
        final List<double> f = motionFeaturesOf(track(speed: 1.4, count: 12))!;

        expect(f[kModeFeatureOrder.indexOf('v_mean')], closeTo(1.4, 0.01));
        expect(f[kModeFeatureOrder.indexOf('v_std')], closeTo(0, 1e-6));
        expect(f[kModeFeatureOrder.indexOf('a_abs_mean')], closeTo(0, 1e-6));
        expect(f[kModeFeatureOrder.indexOf('heading_rate')], closeTo(0, 1e-6));
        expect(f[kModeFeatureOrder.indexOf('stop_ratio')], 0);
        expect(f[kModeFeatureOrder.indexOf('sinuosity')], closeTo(1, 1e-6));
      },
    );

    test('đứng yên: dừng 100%, không đổi hướng, độ quanh co 0', () {
      final List<double> f = motionFeaturesOf(track(speed: 0, count: 12))!;

      expect(f[kModeFeatureOrder.indexOf('stop_ratio')], 1);
      expect(f[kModeFeatureOrder.indexOf('v_max')], 0);
      expect(f[kModeFeatureOrder.indexOf('sinuosity')], 0);
    });

    test('ít hơn 6 điểm: không đủ dữ liệu', () {
      expect(motionFeaturesOf(track(speed: 1.4, count: 5)), isNull);
    });

    test('điểm GPS nhảy (trên 70 m/s) bị loại, không làm hỏng đặc trưng', () {
      final List<TrackPoint> pts = track(speed: 1.4, count: 12);
      pts[6] = TrackPoint(
        position: const LatLng(10.5, 106.7),
        accuracyM: 5,
        timestamp: pts[6].timestamp,
      );

      final List<double> f = motionFeaturesOf(pts)!;

      expect(f.every((double e) => e.isFinite), isTrue);
      expect(f[kModeFeatureOrder.indexOf('v_max')], lessThan(70));
    });

    test('thời gian không tăng: các bước đó bị bỏ, kết quả vẫn hữu hạn', () {
      final List<TrackPoint> pts = track(speed: 1.4, count: 12);
      pts[4] = pts[3];

      final List<double> f = motionFeaturesOf(pts)!;

      expect(f.every((double e) => e.isFinite), isTrue);
    });
  });

  group('DecisionTree', () {
    List<double> withP85(double v) => <double>[0, 0, v, 0, 0, 0, 0, 0, 0, 0];

    test('predictProba trả xác suất các nhóm ở nút lá', () {
      expect(toyTree.predictProba(withP85(1.0)), <double>[1, 0, 0, 0]);
      expect(toyTree.predictProba(withP85(5.0)), <double>[0, 0, 0, 1]);
    });

    test('đi nhánh trái khi nhỏ hơn hoặc bằng ngưỡng, phải khi lớn hơn', () {
      expect(toyTree.predict(withP85(1.0)), 0);
      expect(toyTree.predict(withP85(2.0)), 0);
      expect(toyTree.predict(withP85(2.5)), 3);
    });

    test('so sánh ở float32 như scikit-learn: giá trị sát ngưỡng làm tròn về ngưỡng', () {
      expect(toyTree.predict(withP85(2.0000000001)), 0);
      expect(toyTree.predict(withP85(2.0001)), 3);
    });
  });

  group('classifyTrack', () {
    test('đi bộ 3 phút: ba cửa sổ, đều là walk', () {
      final List<ModeWindow> w = classifyTrack(
        track(speed: 1.4, count: 36),
        toy,
      );

      expect(w, hasLength(3));
      expect(w.map((ModeWindow e) => e.mode), everyElement('walk'));
    });

    test('chạy nhanh: phân loại là motor', () {
      final List<ModeWindow> w = classifyTrack(
        track(speed: 12, count: 24),
        toy,
      );

      expect(w, isNotEmpty);
      expect(w.map((ModeWindow e) => e.mode), everyElement('motor'));
    });

    test('đổi phương tiện giữa chừng: cửa sổ đầu walk, cửa sổ sau motor', () {
      final List<TrackPoint> pts = <TrackPoint>[
        ...track(speed: 1.4, count: 12),
        ...track(speed: 12, count: 12, startSec: 60),
      ];

      final List<ModeWindow> w = classifyTrack(pts, toy);

      expect(w.map((ModeWindow e) => e.mode), <String>['walk', 'motor']);
    });

    test('cửa sổ cuối quá ngắn (dưới nửa cửa sổ) bị bỏ', () {
      final List<TrackPoint> pts = <TrackPoint>[
        ...track(speed: 1.4, count: 36),
        ...track(speed: 1.4, count: 2, startSec: 182),
      ];

      expect(classifyTrack(pts, toy), hasLength(3));
    });

    test('cửa sổ có dưới 6 điểm bị bỏ', () {
      expect(
        classifyTrack(track(speed: 1.4, count: 12, stepSec: 20), toy),
        isEmpty,
      );
    });

    test('không có điểm nào: danh sách rỗng', () {
      expect(classifyTrack(const <TrackPoint>[], toy), isEmpty);
    });

    test('điểm đưa vào lộn xộn thứ tự: vẫn cho kết quả đúng', () {
      final List<TrackPoint> pts = track(
        speed: 1.4,
        count: 36,
      ).reversed.toList();

      expect(classifyTrack(pts, toy), hasLength(3));
    });
  });
  group('ModeClassifier gộp xe buýt vào xe cơ giới', () {
    // Một nút lá duy nhất: walk 0,25, bike 0, bus 0,45, motor 0,30.
    const DecisionTree leaf = DecisionTree(
      feature: <int>[-1],
      threshold: <double>[-2.0],
      left: <int>[-1],
      right: <int>[-1],
      klass: <int>[2],
      proba: <double>[0.25, 0.0, 0.45, 0.30],
    );
    const List<String> names = <String>['walk', 'bike', 'bus', 'motor'];
    final List<double> x = List<double>.filled(10, 0);

    test('không gộp: chọn xe buýt vì 45% lớn hơn 30%', () {
      expect(const ModeClassifier(leaf, names).predict(x), 'bus');
    });

    test(
      'gộp: cộng xác suất xe buýt vào xe cơ giới (75%) nên chọn xe cơ giới',
      () {
        const ModeClassifier merged = ModeClassifier(
          leaf,
          names,
          mergeInto: <String, String>{'bus': 'motor'},
        );

        expect(merged.classes, <String>['walk', 'bike', 'motor']);
        final List<double> p = merged.predictProba(x);
        expect(p[0], closeTo(0.25, 1e-9));
        expect(p[1], closeTo(0, 1e-9));
        expect(p[2], closeTo(0.75, 1e-9));
        expect(merged.predict(x), 'motor');
      },
    );

    test('cây đi kèm app chỉ còn ba nhóm đầu ra', () {
      expect(ModeClassifier.bundled.classes, <String>['walk', 'bike', 'motor']);
    });
  });
}
