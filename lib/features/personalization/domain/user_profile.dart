import 'dart:math' as math;

import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/note_signal.dart';
import '../../places/domain/intent_ranking.dart' show categoryPreferences;
import 'place_history.dart';
import 'preference_model.dart';

/// Hồ sơ sở thích dựng từ ghi chú (rõ ràng) và lịch sử hoạt động (ngầm). Hàm thuần: cùng đầu vào, cùng kết quả.
///
/// Sở thích nhóm:
/// - có cả hai nguồn: `0,6 x (từ ghi chú) + 0,4 x (từ lịch sử)`, mỗi nguồn chuẩn hóa theo nhóm cao nhất của nó;
/// - chỉ một nguồn: dùng nguồn đó (nên hồ sơ chỉ có ghi chú cho kết quả y hệt hành vi cũ);
/// - không có nguồn nào: trung tính (0,5).
class UserProfile implements PreferenceModel, VisitCounts, CategoryProfile {
  const UserProfile._({
    required Map<NoteCategory, double> categories,
    required Map<String, double> affinities,
    required Map<NoteCategory, Map<String, double>> slots,
    required Map<String, int> visits,
  }) : _categories = categories,
       _affinities = affinities,
       _slots = slots,
       _visits = visits;

  static const UserProfile empty = UserProfile._(
    categories: <NoteCategory, double>{},
    affinities: <String, double>{},
    slots: <NoteCategory, Map<String, double>>{},
    visits: <String, int>{},
  );

  static const double noteWeight = 0.6;
  static const double historyWeight = 0.4;

  factory UserProfile.build({
    required Iterable<NoteSignal> notes,
    required Iterable<PlaceHistoryEntry> history,
    required DateTime now,
  }) {
    final Map<NoteCategory, double> fromNotes = categoryPreferences(notes);

    final Map<NoteCategory, double> catSums = <NoteCategory, double>{};
    final Map<String, double> scores = <String, double>{};
    final Map<NoteCategory, Map<String, double>> slotSums =
        <NoteCategory, Map<String, double>>{};
    final Map<String, int> visits = <String, int>{};

    for (final PlaceHistoryEntry e in history) {
      if (e.visits > 0) visits[e.placeId] = e.visits;
      final double s = e.score(now);
      if (s <= 0) continue;
      scores[e.placeId] = s;
      final NoteCategory? c = e.category;
      if (c == null) continue;
      catSums[c] = (catSums[c] ?? 0.0) + s;
      final Map<String, double> bySlot = slotSums.putIfAbsent(
        c,
        () => <String, double>{},
      );
      for (final String slot in kTimeSlots) {
        final double w = e.slotWeight(slot, now);
        if (w > 0) bySlot[slot] = (bySlot[slot] ?? 0.0) + w;
      }
    }

    final Map<NoteCategory, double> fromHistory = _normalize(catSums);

    final Map<NoteCategory, double> categories;
    if (fromNotes.isNotEmpty && fromHistory.isNotEmpty) {
      categories = <NoteCategory, double>{
        for (final NoteCategory c in <NoteCategory>{
          ...fromNotes.keys,
          ...fromHistory.keys,
        })
          c:
              noteWeight * (fromNotes[c] ?? 0.0) +
              historyWeight * (fromHistory[c] ?? 0.0),
      };
    } else if (fromNotes.isNotEmpty) {
      categories = fromNotes;
    } else {
      categories = fromHistory;
    }

    return UserProfile._(
      categories: categories,
      affinities: _normalize(scores),
      slots: <NoteCategory, Map<String, double>>{
        for (final MapEntry<NoteCategory, Map<String, double>> kv
            in slotSums.entries)
          kv.key: _normalize(kv.value),
      },
      visits: visits,
    );
  }

  final Map<NoteCategory, double> _categories;
  final Map<String, double> _affinities;
  final Map<NoteCategory, Map<String, double>> _slots;
  final Map<String, int> _visits;

  static Map<K, double> _normalize<K>(Map<K, double> sums) {
    if (sums.isEmpty) return <K, double>{};
    final double max = sums.values.reduce(math.max);
    if (max <= 0) return <K, double>{};
    return <K, double>{
      for (final MapEntry<K, double> kv in sums.entries) kv.key: kv.value / max,
    };
  }

  @override
  bool get isEmpty => _categories.isEmpty && _affinities.isEmpty;

  @override
  double categoryPreference(NoteCategory c) =>
      _categories.isEmpty ? 0.5 : (_categories[c] ?? 0.0);

  @override
  double placeAffinity(String placeId) => _affinities[placeId] ?? 0.0;

  @override
  double slotAffinity(NoteCategory c, String slot) => _slots[c]?[slot] ?? 0.0;

  @override
  int visitCount(String placeId) => _visits[placeId] ?? 0;

  @override
  Map<NoteCategory, double> get categoryLevels =>
      Map<NoteCategory, double>.unmodifiable(_categories);
}
