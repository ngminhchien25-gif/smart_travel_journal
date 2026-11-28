import 'package:latlong2/latlong.dart';

import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/personalization/domain/place_history.dart';
import 'package:smart_travel_journal/features/personalization/domain/place_history_store.dart';
import 'package:smart_travel_journal/features/personalization/domain/preference_model.dart';
import 'package:smart_travel_journal/features/personalization/domain/visit_recorder.dart';
import 'package:smart_travel_journal/features/places/domain/entities/note_signal.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_event.dart';

const LatLng here = LatLng(10.78, 106.70);

/// Điểm cách [here] [meters] mét về phía bắc.
LatLng away(double meters) => LatLng(here.latitude + meters / 111320.0, here.longitude);

Place testPlace(String id, String name, double meters, {NoteCategory c = NoteCategory.food}) => Place(
      id: id,
      name: name,
      category: c,
      position: away(meters),
      fetchedAt: DateTime.utc(2026, 11, 8),
    );

NoteSignal testNote(NoteCategory c, {double meters = 5000, int? rating, bool deleted = false}) =>
    NoteSignal(category: c, position: away(meters), rating: rating, isDeleted: deleted);

PlaceEvent historyEvent(
  String placeId,
  PlaceEventType type,
  DateTime at, {
  String? slot = 'noon',
}) =>
    PlaceEvent(
      id: '$placeId-${type.wire}-${at.millisecondsSinceEpoch}',
      placeId: placeId,
      type: type,
      occurredAt: at.toUtc(),
      timeSlot: slot,
    );

/// Mục lịch sử dựng từ một chuỗi sự kiện cùng thời điểm.
PlaceHistoryEntry historyOf(
  String id,
  NoteCategory c,
  List<PlaceEventType> types,
  DateTime at, {
  String slot = 'noon',
}) {
  PlaceHistoryEntry e = PlaceHistoryEntry.empty(id, at, category: c);
  for (final PlaceEventType t in types) {
    e = e.applied(
      PlaceEvent(
        id: '$id-${t.wire}-${e.events}',
        placeId: id,
        type: t,
        occurredAt: at.toUtc(),
        timeSlot: slot,
      ),
      category: c,
    );
  }
  return e;
}

/// Lịch sử trong bộ nhớ, dùng thay cho Hive trong test.
class InMemoryHistoryStore implements PlaceHistoryStore {
  final Map<String, PlaceHistoryEntry> entries = <String, PlaceHistoryEntry>{};
  bool failOnRecord = false;
  bool failOnRead = false;

  @override
  Future<void> record(PlaceEvent event, {NoteCategory? category}) async {
    if (failOnRecord) throw StateError('record hỏng');
    final PlaceHistoryEntry base = entries[event.placeId] ??
        PlaceHistoryEntry.empty(event.placeId, event.occurredAt, category: category);
    entries[event.placeId] = base.applied(event, category: category);
  }

  @override
  List<PlaceHistoryEntry> all() {
    if (failOnRead) throw StateError('đọc hỏng');
    return entries.values.toList();
  }

  @override
  Future<void> clear() async => entries.clear();
}

class InMemoryVisitDays implements VisitDayStore {
  final Set<String> keys = <String>{};
  DateTime? cleared;

  @override
  bool has(String key) => keys.contains(key);

  @override
  Future<void> add(String key) async => keys.add(key);

  @override
  DateTime? get clearedAt => cleared;

  @override
  Future<void> clear(DateTime at) async {
    keys.clear();
    cleared = at;
  }
}

/// Hồ sơ giả với mức gần gũi đặt tay.
class FakePreferenceModel implements PreferenceModel {
  FakePreferenceModel({
    this.affinity = const <String, double>{},
    this.empty = false,
    this.category = 0.5,
  });

  final Map<String, double> affinity;
  final bool empty;
  final double category;

  @override
  bool get isEmpty => empty;

  @override
  double categoryPreference(NoteCategory c) => category;

  @override
  double placeAffinity(String placeId) => affinity[placeId] ?? 0.0;

  @override
  double slotAffinity(NoteCategory c, String slot) => 0.0;
}
