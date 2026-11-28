import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/domain/history_recorder.dart';
import 'package:smart_travel_journal/features/personalization/domain/preference_model.dart';
import 'package:smart_travel_journal/features/personalization/domain/profile_service.dart';
import 'package:smart_travel_journal/features/personalization/domain/user_profile.dart';
import 'package:smart_travel_journal/features/places/domain/entities/note_signal.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';
import 'package:smart_travel_journal/features/places/domain/entities/search_intent.dart';
import 'package:smart_travel_journal/features/places/domain/intent_ranking.dart';
import 'package:smart_travel_journal/features/places/domain/place_search_index.dart';

import '../../helpers/personalization_test_data.dart';

final DateTime now = DateTime.utc(2026, 11, 20, 3);

const SearchIntent food = SearchIntent(categories: <NoteCategory>{NoteCategory.food});
const SearchIntent foodOrCafe =
    SearchIntent(categories: <NoteCategory>{NoteCategory.food, NoteCategory.cafe});

List<String> ids(List<IntentHit> hits) => <String>[for (final IntentHit h in hits) h.place.id];

List<IntentHit> rank(
  List<Place> places, {
  SearchIntent intent = food,
  List<NoteSignal> notes = const <NoteSignal>[],
  PreferenceModel? preferences,
}) =>
    rankByIntent(places: places, intent: intent, notes: notes, near: here, preferences: preferences);

/// Mô phỏng người dùng thật: sự kiện đi qua bộ ghi vào kho, rồi dựng hồ sơ từ kho.
Future<PreferenceModel> profileAfter(
  List<(String, NoteCategory, PlaceEventType)> actions, {
  List<NoteSignal> notes = const <NoteSignal>[],
}) async {
  final InMemoryHistoryStore store = InMemoryHistoryStore();
  final Map<String, NoteCategory> cat = <String, NoteCategory>{
    for (final (String id, NoteCategory c, PlaceEventType _) in actions) id: c,
  };
  final PlaceHistoryRecorder r = PlaceHistoryRecorder(store: store, categoryOf: (String id) => cat[id]);
  for (final (String id, NoteCategory _, PlaceEventType t) in actions) {
    await r.record(historyEvent(id, t, now));
  }
  return UserProfile.build(notes: notes, history: store.all(), now: now);
}

void main() {
  group('không có cá nhân hóa thì y như cũ', () {
    final List<Place> places = <Place>[
      testPlace('a', 'A', 100),
      testPlace('b', 'B', 700),
      testPlace('c', 'C', 1500),
    ];
    final List<NoteSignal> notes = <NoteSignal>[testNote(NoteCategory.food, meters: 700, rating: 5)];

    test('preferences null, hồ sơ rỗng: cùng thứ hạng, cùng điểm', () {
      final List<IntentHit> base = rank(places, notes: notes);
      final List<IntentHit> empty = rank(places, notes: notes, preferences: UserProfile.empty);

      expect(ids(empty), ids(base));
      expect(<double>[for (final IntentHit h in empty) h.score], <double>[for (final IntentHit h in base) h.score]);
      expect(empty.every((IntentHit h) => h.reasons.isEmpty), isTrue);
    });

    test('hồ sơ chỉ dựng từ ghi chú cho cùng thứ hạng với cách cũ', () {
      final List<Place> mixed = <Place>[testPlace('f', 'F', 100), testPlace('c', 'C', 300, c: NoteCategory.cafe)];
      final List<NoteSignal> n = <NoteSignal>[
        testNote(NoteCategory.cafe, rating: 5),
        testNote(NoteCategory.cafe, rating: 5),
        testNote(NoteCategory.food, rating: 1),
      ];
      final UserProfile p = UserProfile.build(notes: n, history: const [], now: now);

      expect(ids(rank(mixed, intent: foodOrCafe, notes: n, preferences: p)), ids(rank(mixed, intent: foodOrCafe, notes: n)));
    });
  });

  group('lịch sử đẩy địa điểm quen lên cao', () {
    final List<Place> two = <Place>[testPlace('gan', 'Gần', 100), testPlace('quen', 'Quen', 300)];

    test('chưa có lịch sử: gần hơn thắng', () {
      expect(ids(rank(two)), <String>['gan', 'quen']);
    });

    test('sau khi mở, lưu, chỉ đường nơi quen (cùng nhóm), nơi đó lên đầu dù xa hơn', () async {
      final PreferenceModel p = await profileAfter(<(String, NoteCategory, PlaceEventType)>[
        ('quen', NoteCategory.food, PlaceEventType.open),
        ('quen', NoteCategory.food, PlaceEventType.save),
        ('quen', NoteCategory.food, PlaceEventType.directions),
      ]);

      expect(ids(rank(two, preferences: p)), <String>['quen', 'gan']);
    });

    test('ProfileService + kho: cùng kết quả như dựng trực tiếp', () async {
      final InMemoryHistoryStore store = InMemoryHistoryStore();
      final PlaceHistoryRecorder r = PlaceHistoryRecorder(store: store, categoryOf: (String id) => NoteCategory.food);
      await r.record(historyEvent('quen', PlaceEventType.visit, now));

      final PreferenceModel p = ProfileService(store: store, clock: () => now).build(const []);

      expect(ids(rank(two, preferences: p)), <String>['quen', 'gan']);
    });

    test('bỏ qua (dismiss) nhiều lần thì không được đẩy lên', () async {
      final PreferenceModel p = await profileAfter(<(String, NoteCategory, PlaceEventType)>[
        ('quen', NoteCategory.food, PlaceEventType.open),
        ('quen', NoteCategory.food, PlaceEventType.dismiss),
        ('quen', NoteCategory.food, PlaceEventType.dismiss),
      ]);

      expect(ids(rank(two, preferences: p)), <String>['gan', 'quen']);
    });

    test('lịch sử cũ (phân rã) nhẹ hơn: không còn đủ sức đẩy lên', () async {
      // một mục rất cũ và một mục mới: mục mới có gần gũi 1, mục cũ gần 0
      final InMemoryHistoryStore store = InMemoryHistoryStore();
      store.entries['quen'] = historyOf('quen', NoteCategory.food, <PlaceEventType>[PlaceEventType.visit], now.subtract(const Duration(days: 300)));
      store.entries['khac'] = historyOf('khac', NoteCategory.food, <PlaceEventType>[PlaceEventType.visit], now);
      final UserProfile q = UserProfile.build(notes: const <NoteSignal>[], history: store.all(), now: now);

      expect(q.placeAffinity('quen'), lessThan(0.001));
      expect(ids(rank(two, preferences: q)), <String>['gan', 'quen']);
    });
  });

  group('sở thích nhóm từ lịch sử', () {
    test('nhóm hay dùng thắng nơi gần hơn thuộc nhóm ít dùng', () async {
      final List<Place> places = <Place>[
        testPlace('an', 'Ăn', 100),
        testPlace('cf', 'Cà phê', 400, c: NoteCategory.cafe),
      ];
      final PreferenceModel p = await profileAfter(<(String, NoteCategory, PlaceEventType)>[
        ('cf-khac-1', NoteCategory.cafe, PlaceEventType.visit),
        ('cf-khac-2', NoteCategory.cafe, PlaceEventType.save),
      ]);

      expect(ids(rank(places, intent: foodOrCafe)), <String>['an', 'cf']);
      expect(ids(rank(places, intent: foodOrCafe, preferences: p)), <String>['cf', 'an']);
    });
  });

  group('trọng số', () {
    test('tổng trọng số bằng 1: nơi tốt nhất mọi mặt được điểm 1', () {
      final FakePreferenceModel p = FakePreferenceModel(affinity: <String, double>{'x': 1.0}, category: 1.0);
      final List<IntentHit> hits = rank(
        <Place>[testPlace('x', 'X', 0)],
        notes: <NoteSignal>[testNote(NoteCategory.food, meters: 0, rating: 5)],
        preferences: p,
      );

      expect(hits.single.score, closeTo(1.0, 1e-9));
    });

    test('muốn nơi chất lượng: điểm đã chấm vẫn thắng cả khoảng cách lẫn gần gũi', () {
      final FakePreferenceModel p = FakePreferenceModel(affinity: <String, double>{'quen': 1.0});
      final List<IntentHit> hits = rank(
        <Place>[testPlace('quen', 'Quen', 100), testPlace('cham', 'Đã chấm 5 sao', 1500)],
        intent: const SearchIntent(categories: <NoteCategory>{NoteCategory.food}, quality: true),
        notes: <NoteSignal>[testNote(NoteCategory.food, meters: 1500, rating: 5)],
        preferences: p,
      );

      expect(ids(hits), <String>['cham', 'quen']);
    });

    test('điểm luôn nằm trong 0..1', () {
      final FakePreferenceModel p = FakePreferenceModel(affinity: <String, double>{'a': 1.0, 'b': 0.3}, category: 1.0);
      final List<IntentHit> hits = rank(<Place>[testPlace('a', 'A', 0), testPlace('b', 'B', 2999)], preferences: p);

      for (final IntentHit h in hits) {
        expect(h.score, inInclusiveRange(0, 1));
      }
    });
  });

  group('lý do hiển thị', () {
    test('chỉ nêu khi do dữ liệu thật của người dùng', () async {
      final List<Place> places = <Place>[
        testPlace('hai-lan', 'Hai lần', 100),
        testPlace('mot-lan', 'Một lần', 200),
        testPlace('da-xem', 'Đã xem', 300),
        testPlace('la', 'Lạ', 400),
      ];
      final PreferenceModel p = await profileAfter(<(String, NoteCategory, PlaceEventType)>[
        ('hai-lan', NoteCategory.food, PlaceEventType.visit),
        ('hai-lan', NoteCategory.food, PlaceEventType.visit),
        ('mot-lan', NoteCategory.food, PlaceEventType.visit),
        ('da-xem', NoteCategory.food, PlaceEventType.directions),
      ]);

      final Map<String, List<String>> reasons = <String, List<String>>{
        for (final IntentHit h in rank(places, preferences: p)) h.place.id: h.reasons,
      };

      expect(reasons['hai-lan'], <String>['Bạn đã ghé nhiều lần']);
      expect(reasons['mot-lan'], <String>['Bạn đã ghé nơi này']);
      expect(reasons['da-xem'], <String>['Bạn đã xem nơi này trước đây']);
      // nhóm ăn uống là nhóm duy nhất có dữ liệu nên "Lạ" hợp sở thích nhóm, và chỉ có lý do đó
      expect(reasons['la'], <String>['Hợp sở thích của bạn']);
    });

    test('nhóm không có dữ liệu thì không có lý do', () async {
      final PreferenceModel p = await profileAfter(<(String, NoteCategory, PlaceEventType)>[
        ('cf-khac', NoteCategory.cafe, PlaceEventType.visit),
      ]);

      final List<IntentHit> hits = rank(<Place>[testPlace('a', 'A', 100)], preferences: p);

      expect(hits.single.reasons, isEmpty);
    });

    test('không truyền hồ sơ thì không có lý do', () {
      expect(rank(<Place>[testPlace('a', 'A', 100)]).single.reasons, isEmpty);
    });
  });

  group('tìm theo tên: cùng mức khớp, cùng khoảng cách', () {
    final PlaceSearchIndex index = PlaceSearchIndex(<Place>[
      testPlace('a', 'Cà phê A', 100, c: NoteCategory.cafe),
      testPlace('b', 'Cà phê B', 100, c: NoteCategory.cafe),
    ]);

    List<String> found(String q, {PreferenceModel? preferences}) =>
        <String>[for (final SearchHit h in index.search(q, preferences: preferences)) h.place.id];

    test('không có hồ sơ: thứ tự cũ (theo mã)', () {
      expect(found('ca phe'), <String>['a', 'b']);
    });

    test('địa điểm gần gũi hơn lên trước', () {
      final FakePreferenceModel p = FakePreferenceModel(affinity: <String, double>{'b': 0.8});

      expect(found('ca phe', preferences: p), <String>['b', 'a']);
    });

    test('gần gũi không thắng mức khớp tên', () {
      final PlaceSearchIndex idx = PlaceSearchIndex(<Place>[
        testPlace('chinh', 'Cà phê', 100, c: NoteCategory.cafe),
        testPlace('phu', 'Quán cà phê Sân Vườn', 100, c: NoteCategory.cafe),
      ]);
      final FakePreferenceModel p = FakePreferenceModel(affinity: <String, double>{'phu': 1.0});

      final List<SearchHit> hits = idx.search('ca phe', preferences: p);

      expect(hits.first.place.id, 'chinh');
    });

    test('khoảng cách khác nhau thì gần hơn vẫn thắng gần gũi', () {
      final PlaceSearchIndex idx = PlaceSearchIndex(<Place>[
        testPlace('gan', 'Cà phê A', 50, c: NoteCategory.cafe),
        testPlace('xa', 'Cà phê B', 900, c: NoteCategory.cafe),
      ]);
      final FakePreferenceModel p = FakePreferenceModel(affinity: <String, double>{'xa': 1.0});

      final List<SearchHit> hits = idx.search('ca phe', near: here, preferences: p);

      expect(hits.first.place.id, 'gan');
    });
  });
}
