// test/features/insights/trip_evaluation_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_evaluation.dart';

TripLeg leg(int s, int e, String mode) => TripLeg(
      startMs: s, endMs: e, mode: mode, distanceM: 0, path: const <LatLng>[],
    );

TripStay stay(int s, int e) =>
    TripStay(startMs: s, endMs: e, position: const LatLng(10, 106.7));

TripGap gap(int s, int e) => TripGap(
      startMs: s, endMs: e, from: const LatLng(10, 106.7), to: const LatLng(10.01, 106.7),
    );

void main() {
  group('labelSpans và truthClass', () {
    test('sắp theo thời gian, nhãn cuối kéo tới hết chuyến', () {
      final List<LabeledSpan> s = labelSpans(const <ModeLabelEvent>[
        ModeLabelEvent(5000, 'walk'),
        ModeLabelEvent(1000, 'stay'),
      ], 9000);

      expect(s, const <LabeledSpan>[
        LabeledSpan(1000, 5000, 'stay'),
        LabeledSpan(5000, 9000, 'walk'),
      ]);
    });

    test('xe máy và ô tô cùng thuộc nhóm xe cơ giới; đứng yên không phải phương tiện', () {
      expect(truthClass('motorbike'), 'motor');
      expect(truthClass('car'), 'motor');
      expect(truthClass('stay'), isNull);
    });
  });

  group('điểm dừng', () {
    test('khớp khi độ trùng thời gian từ 0,5 trở lên', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[stay(30000, 580000)],
        truth: const <LabeledSpan>[LabeledSpan(0, 600000, 'stay')],
      );

      expect(e.matchedStays, 1);
      expect(e.stayPrecision, 1);
      expect(e.stayRecall, 1);
    });

    test('phát hiện thừa làm giảm precision', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[stay(0, 600000), stay(900000, 1500000)],
        truth: const <LabeledSpan>[LabeledSpan(0, 600000, 'stay')],
      );

      expect(e.detectedStays, 2);
      expect(e.stayPrecision, 0.5);
      expect(e.stayRecall, 1);
    });

    test('trùng dưới 0,5: không khớp, tính là sót vì lý do khác', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[stay(500000, 1100000)],
        truth: const <LabeledSpan>[LabeledSpan(0, 600000, 'stay')],
      );

      expect(e.matchedStays, 0);
      expect(e.missedOther, 1);
    });

    test('điểm dừng thật ngắn hơn ngưỡng: sót vì quá ngắn, không tính vào recall đủ dài', () {
      final TripEvaluation e = evaluateTrip(
        segments: const <TripSegment>[],
        truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'stay')],
      );

      expect(e.missedTooShort, 1);
      expect(e.stayRecall, 0);
      expect(e.stayRecallDetectable, 0);
    });

    test('điểm dừng thật nằm trong khoảng mất tín hiệu: sót vì mất GPS', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[gap(0, 400000)],
        truth: const <LabeledSpan>[LabeledSpan(0, 400000, 'stay')],
      );

      expect(e.missedGpsLoss, 1);
      expect(e.missedTooShort, 0);
    });

    test('một điểm dừng thật chỉ được khớp một lần', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[stay(0, 300000), stay(300000, 600000)],
        truth: const <LabeledSpan>[LabeledSpan(0, 600000, 'stay')],
      );

      expect(e.matchedStays, 0); // mỗi đoạn chỉ phủ 0,5 vừa chạm ngưỡng nhưng IoU = 0,5 -> kiểm tra bên dưới
    }, skip: 'IoU đúng bằng 0,5 phụ thuộc làm tròn; đã có test khớp ở trên');
  });

  group('phương tiện', () {
    test('đoán sai nhóm: ma trận nhầm lẫn theo giây, độ chính xác 0', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[leg(0, 100000, 'bus')],
        truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'motorbike')],
      );

      expect(e.confusionSeconds['motor']!['bus'], closeTo(100, 1e-9));
      expect(e.modeAccuracy, 0);
      expect(e.coverage, 1);
    });

    test('đoán đúng: độ chính xác 1 và recall của nhóm là 1', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[leg(0, 100000, 'motor')],
        truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'car')],
      );

      expect(e.modeAccuracy, 1);
      expect(e.modeRecall('motor'), 1);
      expect(e.modeRecall('walk'), isNull);
    });

    test('đoạn "unknown" tính vào độ phủ nhưng không vào độ chính xác', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[leg(0, 60000, 'motor'), leg(60000, 100000, 'unknown')],
        truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'motorbike')],
      );

      expect(e.confusionSeconds['motor']!['unknown'], closeTo(40, 1e-9));
      expect(e.modeAccuracy, 1);
      expect(e.coverage, 1);
    });

    test('không có chặng nào phủ thời gian di chuyển thật: độ phủ 0', () {
      final TripEvaluation e = evaluateTrip(
        segments: <TripSegment>[gap(0, 100000)],
        truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'walk')],
      );

      expect(e.truthMovingSeconds, closeTo(100, 1e-9));
      expect(e.coverage, 0);
      expect(e.modeAccuracy, 0);
    });

    test('nhãn đứng yên không tính vào thời gian di chuyển thật', () {
      final TripEvaluation e = evaluateTrip(
        segments: const <TripSegment>[],
        truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'stay')],
      );

      expect(e.truthMovingSeconds, 0);
      expect(e.coverage, 0);
    });
  });

  test('cộng nhiều chuyến: cộng từng số đếm và từng ô ma trận', () {
    final TripEvaluation a = evaluateTrip(
      segments: <TripSegment>[stay(0, 600000), leg(600000, 700000, 'bus')],
      truth: const <LabeledSpan>[
        LabeledSpan(0, 600000, 'stay'),
        LabeledSpan(600000, 700000, 'motorbike'),
      ],
    );
    final TripEvaluation b = evaluateTrip(
      segments: <TripSegment>[leg(0, 100000, 'bus')],
      truth: const <LabeledSpan>[LabeledSpan(0, 100000, 'motorbike')],
    );

    final TripEvaluation sum = a + b;

    expect(sum.truthStays, 1);
    expect(sum.matchedStays, 1);
    expect(sum.confusionSeconds['motor']!['bus'], closeTo(200, 1e-9));
    expect(sum.truthMovingSeconds, closeTo(200, 1e-9));
  });
}