// test/features/insights/trip_diary_narrative_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/insights/domain/stay_namer.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_analysis.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_archive.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_correction.dart';
import 'package:smart_travel_journal/features/insights/domain/trip_narrative.dart';
import 'package:smart_travel_journal/features/insights/presentation/cubit/trip_diary_cubit.dart';
import 'package:smart_travel_journal/features/insights/presentation/cubit/trip_diary_state.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/journey.dart';
import 'package:smart_travel_journal/features/journey/domain/entities/track_point.dart';

import '../../helpers/trip_test_data.dart';

class FakeArchive implements TripArchive {
  final Map<String, List<TrackPoint>> raw = <String, List<TrackPoint>>{};

  @override
  Future<void> saveRaw(String id, List<TrackPoint> r) async => raw[id] = r;

  @override
  List<TrackPoint>? readRaw(String id) => raw[id];

  @override
  Future<void> addLabel(String id, int t, String m) async {}

  @override
  List<ModeLabelEvent> readLabels(String id) => const <ModeLabelEvent>[];
}

class FakeCorrections implements TripCorrectionStore {
  final Map<String, List<TripCorrection>> data = <String, List<TripCorrection>>{};

  @override
  List<TripCorrection> read(String id) => data[id] ?? const <TripCorrection>[];

  @override
  Future<void> save(String id, TripCorrection c) async =>
      data.putIfAbsent(id, () => <TripCorrection>[]).add(c);
}

class FakeNarrator implements TripNarrator {
  Either<Failure, TripNarrative> result = const Right<Failure, TripNarrative>(
    TripNarrative(title: 'Tiêu đề AI', summary: 'Nội dung AI.', source: NarrativeSource.ai),
  );
  final List<DiaryRequest> requests = <DiaryRequest>[];

  @override
  Future<Either<Failure, TripNarrative>> narrate(DiaryRequest r) async {
    requests.add(r);
    return result;
  }
}

class FakeNarrativeStore implements TripNarrativeStore {
  final Map<String, StoredNarrative> data = <String, StoredNarrative>{};

  @override
  StoredNarrative? read(String id) => data[id];

  @override
  Future<void> save(String id, StoredNarrative s) async => data[id] = s;
}

final Journey journey = Journey(
  id: 'j1',
  name: 'n',
  startedAt: baseTime.subtract(const Duration(seconds: 10)),
);

void main() {
  late FakeArchive archive;
  late FakeNarrator narrator;
  late FakeNarrativeStore store;

  setUp(() {
    archive = FakeArchive();
    narrator = FakeNarrator();
    store = FakeNarrativeStore();
    final List<TrackPoint> walk = line(speed: 1.4, count: 38, stepSec: 8);
    final List<TrackPoint> motor = line(
      lat0: walk.last.position.latitude + 40 / mPerDeg,
      speed: 12,
      count: 60,
      stepSec: 5,
      startSec: 1496,
    );
    archive.raw['j1'] = <TrackPoint>[...walk, ...motor];
  });

  Future<TripDiaryCubit> loaded({bool withNarrator = true}) async {
    final TripDiaryCubit c = TripDiaryCubit(
      archive: archive,
      corrections: FakeCorrections(),
      classifier: toyClassifier,
      namer: StayNamer(
        notes: () async => const <NamedPlace>[],
        osm: (LatLng c, double r) async => const <NamedPlace>[],
      ),
      narrator: withNarrator ? narrator : null,
      narratives: store,
    );
    await c.load(journey);
    return c;
  }

  test('chưa tạo tóm tắt: trạng thái chờ', () async {
    final TripDiaryCubit c = await loaded();

    expect(c.state.narrativeStatus, NarrativeStatus.idle);
    expect(c.state.narrative, isNull);
    await c.close();
  });

  test('không có dịch vụ AI: dùng bản theo mẫu, không có ghi chú lỗi', () async {
    final TripDiaryCubit c = await loaded(withNarrator: false);

    await c.narrate();

    expect(c.state.narrative!.source, NarrativeSource.template);
    expect(c.state.narrativeNote, isNull);
    await c.close();
  });

  test('AI thành công: dùng bản AI, lưu lại, và dữ liệu gửi đi không có tọa độ', () async {
    final TripDiaryCubit c = await loaded();

    await c.narrate();

    expect(c.state.narrative!.source, NarrativeSource.ai);
    expect(c.state.narrativeStatus, NarrativeStatus.ready);
    expect(store.data['j1'], isNotNull);
    final String sent = narrator.requests.single.fingerprint;
    for (final String banned in <String>['lat', 'lng', 'lon', 'position']) {
      expect(sent.contains('"$banned"'), isFalse);
    }
    await c.close();
  });

  test('AI lỗi: dùng bản theo mẫu kèm ghi chú, không lưu', () async {
    narrator.result = const Left<Failure, TripNarrative>(ServerFailure('Dịch vụ AI tạm thời không khả dụng'));
    final TripDiaryCubit c = await loaded();

    await c.narrate();

    expect(c.state.narrative!.source, NarrativeSource.template);
    expect(c.state.narrativeNote, contains('Dịch vụ AI tạm thời không khả dụng'));
    expect(store.data, isEmpty);
    await c.close();
  });

  test('nội dung không đổi: dùng lại bản đã lưu, không gọi AI lần nữa', () async {
    final TripDiaryCubit c = await loaded();
    await c.narrate();

    await c.narrate();

    expect(narrator.requests, hasLength(1));
    await c.close();
  });

  test('viết lại (force): gọi AI lần nữa', () async {
    final TripDiaryCubit c = await loaded();
    await c.narrate();

    await c.narrate(force: true);

    expect(narrator.requests, hasLength(2));
    await c.close();
  });

  test('sau khi sửa phương tiện: nội dung gửi đi khác nên gọi lại AI', () async {
    final TripDiaryCubit c = await loaded();
    await c.narrate();

    await c.correct(c.state.segments.whereType<TripLeg>().last, 'motorbike');
    await c.narrate();

    expect(narrator.requests, hasLength(2));
    expect(narrator.requests.last.segments.last.mode, 'motorbike');
    await c.close();
  });
}