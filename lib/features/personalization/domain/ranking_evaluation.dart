import 'package:latlong2/latlong.dart';

import '../../../core/geo/geo_utils.dart';

import '../../notes/domain/entities/note_category.dart';
import '../../places/domain/entities/note_signal.dart';
import '../../places/domain/entities/place.dart';
import '../../places/domain/entities/place_event.dart';
import '../../places/domain/entities/search_intent.dart';
import '../../places/domain/intent_ranking.dart';
import 'place_history.dart';
import 'user_profile.dart';

/// Nhóm dùng để tìm kiếm và gợi ý (không gồm "khác", "cảnh báo").
const Set<NoteCategory> kSearchableCategories = <NoteCategory>{
  NoteCategory.food,
  NoteCategory.cafe,
  NoteCategory.sightseeing,
  NoteCategory.lodging,
  NoteCategory.shopping,
};

/// Một lượt ghé thật: điểm dừng đã gắn với một địa điểm OSM.
class VisitSample {
  const VisitSample({
    required this.placeId,
    required this.category,
    required this.position,
    required this.at,
  });

  final String placeId;
  final NoteCategory category;

  /// Vị trí điểm dừng (nơi người dùng đứng), dùng làm "gần" khi xếp hạng.
  final LatLng position;
  final DateTime at;
}

enum RankingMethod {
  /// (i) chỉ khoảng cách.
  distanceOnly,

  /// (ii) khoảng cách + sở thích nhóm (cách hiện tại, dựa trên ghi chú).
  withCategory,

  /// (iii) khoảng cách + sở thích + lịch sử (cá nhân hóa mới).
  withHistory,
}

enum EvalScope {
  /// Ứng viên cùng nhóm với nơi đã ghé (đúng mô tả của brief). Trong phạm vi này sở thích nhóm không phân biệt
  /// được các ứng viên, nên (ii) trùng (i); chỉ phần "gần gũi địa điểm" của lịch sử có thể tạo khác biệt.
  sameCategory,

  /// Ứng viên thuộc mọi nhóm tìm kiếm: sở thích nhóm có thể tạo khác biệt.
  allCategories,
}

enum HistoryMode {
  /// Hồ sơ dựng từ MỌI lượt ghé khác (kể cả lượt sau). Đúng "leave-one-out" nhưng không nhân quả.
  leaveOneOut,

  /// Hồ sơ chỉ dựng từ các lượt ghé TRƯỚC lượt đang xét. Nhân quả hơn, ít mẫu có hồ sơ hơn.
  pastOnly,
}

class MethodScore {
  int n = 0;
  int hit3 = 0;
  int hit5 = 0;
  double reciprocalSum = 0.0;

  void add(int rank) {
    n++;
    if (rank <= 3) hit3++;
    if (rank <= 5) hit5++;
    reciprocalSum += 1.0 / rank;
  }

  double get hit3Rate => n == 0 ? 0.0 : hit3 / n;
  double get hit5Rate => n == 0 ? 0.0 : hit5 / n;
  double get mrr => n == 0 ? 0.0 : reciprocalSum / n;
}

class RankingEvaluation {
  RankingEvaluation({
    required this.scope,
    required this.mode,
    required this.n,
    required this.skipped,
    required this.methods,
  });

  final EvalScope scope;
  final HistoryMode mode;

  /// Số lượt ghé đã đưa vào phép đo.
  final int n;

  /// Số lượt ghé bị bỏ (nơi đã ghé không nằm trong tập ứng viên).
  final int skipped;
  final Map<RankingMethod, MethodScore> methods;

  static String _label(RankingMethod m) => switch (m) {
        RankingMethod.distanceOnly => '(i)   chỉ khoảng cách',
        RankingMethod.withCategory => '(ii)  + sở thích nhóm',
        RankingMethod.withHistory => '(iii) + lịch sử',
      };

  String format() {
    final StringBuffer b = StringBuffer()
      ..writeln('Phạm vi ứng viên: ${scope.name}; hồ sơ: ${mode.name}; n = $n (bỏ $skipped)')
      ..writeln('Cách xếp hạng           hit@3   hit@5   MRR');
    for (final RankingMethod m in RankingMethod.values) {
      final MethodScore s = methods[m]!;
      b.writeln('${_label(m).padRight(22)}  '
          '${s.hit3Rate.toStringAsFixed(3)}   ${s.hit5Rate.toStringAsFixed(3)}   ${s.mrr.toStringAsFixed(3)}');
    }
    return b.toString();
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'scope': scope.name,
        'mode': mode.name,
        'n': n,
        'skipped': skipped,
        'methods': <String, Object?>{
          for (final RankingMethod m in RankingMethod.values)
            m.name: <String, Object?>{
              'hit3': methods[m]!.hit3Rate,
              'hit5': methods[m]!.hit5Rate,
              'mrr': methods[m]!.mrr,
            },
        },
      };
}

List<PlaceHistoryEntry> _historyOf(Iterable<VisitSample> visits) {
  final Map<String, PlaceHistoryEntry> byPlace = <String, PlaceHistoryEntry>{};
  for (final VisitSample v in visits) {
    final PlaceHistoryEntry base = byPlace[v.placeId] ??
        PlaceHistoryEntry.empty(v.placeId, v.at, category: v.category);
    byPlace[v.placeId] = base.applied(
      PlaceEvent(
        id: '${v.placeId}@${v.at.millisecondsSinceEpoch}',
        placeId: v.placeId,
        type: PlaceEventType.visit,
        occurredAt: v.at.toUtc(),
        timeSlot: timeSlotName(v.at.toLocal().hour),
      ),
      category: v.category,
    );
  }
  return byPlace.values.toList();
}

/// Phép đo offline "giấu một nơi đã ghé, xem hệ thống có xếp nó lên đầu không".
///
/// Với mỗi lượt ghé `v`: ứng viên = địa điểm trong [radiusM] quanh điểm dừng (cùng nhóm hoặc mọi nhóm, theo [scope]);
/// hồ sơ dựng KHÔNG có `v`; xếp hạng bằng ba cách; ghi hạng của nơi đã ghé.
///
/// Về "ghi chú": dữ liệu xuất chuyến đi không chứa ghi chú, nên cách (ii) và (iii) dùng GHI CHÚ GIẢ LẬP: mỗi lượt ghé
/// khác được coi như người dùng đã ghi chú (chưa chấm điểm) ở đó. Đây là mô phỏng, không phải dữ liệu ghi chú thật.
RankingEvaluation evaluateRankings({
  required List<VisitSample> visits,
  required List<Place> places,
  EvalScope scope = EvalScope.sameCategory,
  HistoryMode mode = HistoryMode.leaveOneOut,
  double radiusM = kIntentRadiusM,
}) {
  final Map<RankingMethod, MethodScore> scores = <RankingMethod, MethodScore>{
    for (final RankingMethod m in RankingMethod.values) m: MethodScore(),
  };
  int used = 0;
  int skipped = 0;

  for (int i = 0; i < visits.length; i++) {
    final VisitSample v = visits[i];
    final Set<NoteCategory> categories =
        scope == EvalScope.sameCategory ? <NoteCategory>{v.category} : kSearchableCategories;
    final List<Place> candidates = <Place>[
      for (final Place p in places)
        if (categories.contains(p.category) && haversineM(v.position, p.position) <= radiusM) p,
    ];
    if (!candidates.any((Place p) => p.id == v.placeId)) {
      skipped++;
      continue;
    }

    final List<VisitSample> others = <VisitSample>[
      for (int j = 0; j < visits.length; j++)
        if (j != i && (mode == HistoryMode.leaveOneOut || visits[j].at.isBefore(v.at))) visits[j],
    ];
    final List<NoteSignal> notes = <NoteSignal>[
      for (final VisitSample o in others) NoteSignal(category: o.category, position: o.position),
    ];
    final UserProfile profile = UserProfile.build(
      notes: notes,
      history: _historyOf(others),
      now: v.at.toUtc(),
    );
    final SearchIntent intent = SearchIntent(categories: categories);

    for (final RankingMethod m in RankingMethod.values) {
      final List<IntentHit> hits = rankByIntent(
        places: candidates,
        intent: intent,
        notes: m == RankingMethod.distanceOnly ? const <NoteSignal>[] : notes,
        near: v.position,
        radiusM: radiusM,
        limit: candidates.length,
        preferences: m == RankingMethod.withHistory ? profile : null,
      );
      final int index = hits.indexWhere((IntentHit h) => h.place.id == v.placeId);
      scores[m]!.add(index + 1);
    }
    used++;
  }

  return RankingEvaluation(scope: scope, mode: mode, n: used, skipped: skipped, methods: scores);
}
