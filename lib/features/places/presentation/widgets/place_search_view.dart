import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:latlong2/latlong.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/error/failures.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../notes/domain/entities/note.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../data/intent_search_service.dart';
import '../../data/place_search_service.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/entities/place.dart';
import '../../domain/entities/place_event.dart';
import '../../domain/entities/search_intent.dart';
import '../../domain/place_search_index.dart';
import '../../../personalization/domain/preference_model.dart';
import '../../../personalization/domain/profile_service.dart';
import '../place_tracking.dart';
import 'place_photo_view.dart';

typedef PlaceSearchFn = List<SearchHit> Function(String query);
typedef PlaceAskAiFn = Future<Either<Failure, IntentSearchResult>> Function(
  String query,
);

List<Note> _notesOf(BuildContext context) {
  try {
    return context.read<NotesCubit>().state.notes;
  } on Object {
    return const <Note>[];
  }
}

/// Hồ sơ sở thích dựng trên máy lúc mở ô tìm; null nếu dịch vụ cá nhân hóa chưa đăng ký (xếp hạng như cũ).
PreferenceModel? _preferencesOf(List<Note> notes) {
  try {
    if (!sl.isRegistered<ProfileService>()) return null;
    return sl<ProfileService>().build(notes);
  } on Object {
    return null;
  }
}

/// Mở ô tìm địa điểm. Tìm theo tên chạy không cần mạng; bấm "Hỏi AI" để tìm theo ý định ("địa điểm hẹn hò",
/// "quán ăn ngon"). Chọn một kết quả thì đóng ô và gọi [onSelectPlace].
Future<void> showPlaceSearchSheet(
  BuildContext context, {
  required LatLng? origin,
  required void Function(AiSuggestion place) onSelectPlace,
}) {
  final PlaceSearchService? service = sl.isRegistered<PlaceSearchService>()
      ? sl<PlaceSearchService>()
      : null;
  final IntentSearchService? intentService =
      sl.isRegistered<IntentSearchService>() ? sl<IntentSearchService>() : null;
  final List<Note> notes = _notesOf(context);
  final PreferenceModel? preferences = _preferencesOf(notes);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) {
      final Size screen = MediaQuery.of(ctx).size;
      final double inset = MediaQuery.of(ctx).viewInsets.bottom;
      // Bàn phím mở thì thu nhỏ ô để không tràn màn hình.
      final double height = math.max(
        240,
        math.min(screen.height * 0.8, screen.height - inset - 120),
      );
      return withPlacePhotos(
        Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: SizedBox(
            height: height,
            child: PlaceSearchView(
              search: (String q) => service == null
                  ? const <SearchHit>[]
                  : service.search(q, near: origin, limit: 30, preferences: preferences),
              askAi: intentService == null
                  ? null
                  : (String q) =>
                        intentService.run(q, near: origin, notes: notes, preferences: preferences),
              onSelectPlace: onSelectPlace,
              onSearched: (String q, int n) =>
                  trackSearch(query: q, resultCount: n),
              onAiSearched: (String q, int n, SearchIntent intent) =>
                  trackSearch(
                    query: q,
                    resultCount: n,
                    intent: intent.toJson(),
                  ),
              onResultTap: (String id) =>
                  trackPlace(id, PlaceEventType.searchClick),
            ),
          ),
        ),
      );
    },
  );
}

enum _AiStatus { idle, loading, failure, result }

/// Ô nhập và danh sách kết quả. Tách riêng khỏi bottom sheet để kiểm thử được.
/// - Tìm theo tên sau [searchDelay] kể từ lần gõ cuối.
/// - Ghi nhận một lần tìm (qua [onSearched]) khi người dùng ngừng gõ [logDelay], bấm vào kết quả hoặc đóng ô,
///   chứ không ghi từng phím; câu tìm dưới 2 ký tự không được ghi.
/// - [askAi] khác null: từ 3 ký tự trở lên hiện nút "Hỏi AI". Kết quả AI thay danh sách theo tên, và lần tìm đó
///   được ghi một lần kèm ý định qua [onAiSearched] (không ghi thêm lần tìm theo tên).
class PlaceSearchView extends StatefulWidget {
  const PlaceSearchView({
    super.key,
    required this.search,
    required this.onSelectPlace,
    this.askAi,
    this.onSearched,
    this.onAiSearched,
    this.onResultTap,
    this.searchDelay = const Duration(milliseconds: 250),
    this.logDelay = const Duration(milliseconds: 1500),
  });

  final PlaceSearchFn search;
  final PlaceAskAiFn? askAi;
  final void Function(AiSuggestion place) onSelectPlace;
  final void Function(String query, int resultCount)? onSearched;
  final void Function(String query, int resultCount, SearchIntent intent)?
  onAiSearched;
  final void Function(String placeId)? onResultTap;
  final Duration searchDelay;
  final Duration logDelay;

  @override
  State<PlaceSearchView> createState() => _PlaceSearchViewState();
}

class _PlaceSearchViewState extends State<PlaceSearchView> {
  static const int _photoLookups = 8;
  static const int _minAiLength = 3;

  final TextEditingController _controller = TextEditingController();
  Timer? _searchTimer;
  Timer? _logTimer;

  String _query = '';
  List<SearchHit> _hits = const <SearchHit>[];

  String? _pendingQuery;
  int _pendingCount = 0;
  List<String> _pendingPhotoIds = const <String>[];

  _AiStatus _ai = _AiStatus.idle;
  IntentSearchResult? _aiResult;
  String? _aiError;
  String _aiQuery = '';
  int _aiRun = 0;

  @override
  void dispose() {
    _searchTimer?.cancel();
    // Đóng ô khi AI còn đang chạy: lần tìm theo tên vẫn phải được ghi một lần.
    if (_ai == _AiStatus.loading && _query.length >= 2) {
      _logTimer?.cancel();
      widget.onSearched?.call(_query, _hits.length);
    } else {
      _flushLog();
    }
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _searchTimer?.cancel();
    if (_ai != _AiStatus.idle && value.trim() != _aiQuery) _resetAi();
    _searchTimer = Timer(widget.searchDelay, () => _run(value));
  }

  void _resetAi() {
    _aiRun++; // bỏ qua kết quả AI đang chờ (nếu có)
    setState(() {
      _ai = _AiStatus.idle;
      _aiResult = null;
      _aiError = null;
    });
  }

  void _run(String value) {
    final String q = value.trim();
    final List<SearchHit> hits = q.isEmpty
        ? const <SearchHit>[]
        : widget.search(q);
    setState(() {
      _query = q;
      _hits = hits;
    });
    _logTimer?.cancel();
    if (q.length >= 2) {
      _pendingQuery = q;
      _pendingCount = hits.length;
      _pendingPhotoIds = <String>[
        for (final SearchHit h in hits.take(_photoLookups)) h.place.id,
      ];
      _logTimer = Timer(widget.logDelay, _flushLog);
    } else {
      _pendingQuery = null;
      _pendingPhotoIds = const <String>[];
    }
  }

  /// Ghi nhận câu tìm đang chờ và xin ảnh cho các kết quả đầu: chỉ khi người dùng đã ngừng gõ, để gõ dở
  /// từng chữ không làm máy chủ đi tìm ảnh cho hàng loạt địa điểm.
  void _flushLog() {
    _logTimer?.cancel();
    final String? q = _pendingQuery;
    if (q == null) return;
    _pendingQuery = null;
    widget.onSearched?.call(q, _pendingCount);
    requestPlacePhotos(_pendingPhotoIds);
    _pendingPhotoIds = const <String>[];
  }

  Future<void> _askAi() async {
    final PlaceAskAiFn? ask = widget.askAi;
    final String q = _query;
    if (ask == null || q.length < _minAiLength) return;
    _logTimer?.cancel();
    _pendingQuery = null; // lần tìm này sẽ được ghi một lần, kèm ý định
    final int run = ++_aiRun;
    setState(() {
      _ai = _AiStatus.loading;
      _aiError = null;
      _aiQuery = q;
    });

    final Either<Failure, IntentSearchResult> result = await ask(q);
    if (!mounted || run != _aiRun) return;

    result.fold(
      (Failure f) {
        setState(() {
          _ai = _AiStatus.failure;
          _aiError = f.message;
        });
        // AI không dùng được: vẫn ghi lần tìm theo tên.
        widget.onSearched?.call(q, _hits.length);
      },
      (IntentSearchResult r) {
        setState(() {
          _ai = _AiStatus.result;
          _aiResult = r;
        });
        widget.onAiSearched?.call(q, r.hits.length, r.intent);
        requestPlacePhotos(<String>[
          for (final IntentHit h in r.hits.take(_photoLookups)) h.place.id,
        ]);
      },
    );
  }

  void _finishSelect(Place place, double distanceM, String reason) {
    widget.onResultTap?.call(place.id);
    Navigator.of(context).pop();
    widget.onSelectPlace(
      AiSuggestion(
        place: place,
        distanceM: distanceM,
        score: 0, // không phải gợi ý của AI nên chi tiết địa điểm không hiện "độ phù hợp"
        reason: reason,
        generatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  void _select(SearchHit hit) {
    _flushLog();
    _finishSelect(hit.place, hit.distanceM ?? 0, 'Kết quả tìm kiếm "$_query".');
  }

  void _selectIntent(IntentHit hit, SearchIntent intent) {
    final String understood = intent.summary.isEmpty
        ? ''
        : ' (AI hiểu: ${intent.summary})';
    _finishSelect(
      hit.place,
      hit.distanceM ?? 0,
      'Phù hợp với tìm kiếm "$_aiQuery"$understood.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const ValueKey<String>('place_search_field'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: _onChanged,
            onSubmitted: (String v) {
              _searchTimer?.cancel();
              _run(v);
              _flushLog();
            },
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Tìm địa điểm: Nhà thờ Đức Bà, cà phê, trường...',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        _aiBar(text),
        const SizedBox(height: 8),
        Expanded(child: _body(context, text)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Dữ liệu địa điểm © OpenStreetMap contributors',
            style: text.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _aiBar(TextTheme text) {
    if (widget.askAi == null || _query.length < _minAiLength)
      return const SizedBox.shrink();
    switch (_ai) {
      case _AiStatus.result:
        return const SizedBox.shrink();
      case _AiStatus.loading:
        return const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 8),
              Text(
                'AI đang hiểu câu tìm...',
                key: ValueKey<String>('place_search_ai_loading'),
              ),
            ],
          ),
        );
      case _AiStatus.failure:
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _aiError ?? 'Không hỏi được AI',
                  key: const ValueKey<String>('place_search_ai_error'),
                  style: text.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey<String>('place_search_ask_ai'),
                onPressed: _askAi,
                child: const Text('Thử lại'),
              ),
            ],
          ),
        );
      case _AiStatus.idle:
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              ActionChip(
                key: const ValueKey<String>('place_search_ask_ai'),
                avatar: const Icon(Icons.auto_awesome, size: 18),
                label: Text(
                  'Hỏi AI về "$_query"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: _askAi,
              ),
              Text(
                'Chỉ gửi câu tìm tới AI, không kèm vị trí của bạn.',
                key: const ValueKey<String>('place_search_ai_privacy'),
                style: text.bodySmall,
              ),
            ],
          ),
        );
    }
  }

  Widget _body(BuildContext context, TextTheme text) {
    final IntentSearchResult? aiResult = _aiResult;
    if (_ai == _AiStatus.result && aiResult != null)
      return _aiResultView(context, text, aiResult);

    if (_query.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Nhập tên địa điểm. Tìm không cần mạng, không phân biệt dấu và chữ hoa.',
          key: const ValueKey<String>('place_search_hint'),
          style: text.bodyMedium,
        ),
      );
    }
    if (_hits.isEmpty) {
      final bool canAskAi =
          widget.askAi != null && _query.length >= _minAiLength;
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Không tìm thấy "$_query" trong dữ liệu địa điểm của ứng dụng (khu vực đã tải sẵn).'
          '${canAskAi ? '\nThử bấm "Hỏi AI" để tìm theo ý định.' : ''}',
          key: const ValueKey<String>('place_search_empty'),
          style: text.bodyMedium,
        ),
      );
    }
    return ListView.builder(
      itemCount: _hits.length,
      itemBuilder: (BuildContext context, int i) {
        final SearchHit hit = _hits[i];
        final NoteCategory c = hit.place.category;
        final double? d = hit.distanceM;
        return ListTile(
          key: ValueKey<String>('search_hit_${hit.place.id}'),
          leading: _thumb(hit.place),
          title: Text(
            hit.place.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            d == null ? c.label : '${c.label} · cách ${formatDistance(d)}',
          ),
          onTap: () => _select(hit),
        );
      },
    );
  }

  Widget _thumb(Place place) {
    final NoteCategory c = place.category;
    return PlacePhotoView(
      placeId: place.id,
      size: 48,
      radius: 8,
      fallback: Center(child: Icon(c.icon, color: c.color)),
    );
  }

  Widget _aiResultView(
    BuildContext context,
    TextTheme text,
    IntentSearchResult r,
  ) {
    final bool anyRated = r.hits.any((IntentHit h) => h.myRating != null);
    final List<NoteCategory> categories = r.intent.categories.toList()
      ..sort((NoteCategory a, NoteCategory b) => a.id.compareTo(b.id));
    return ListView(
      children: <Widget>[
        Card(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.auto_awesome, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        r.intent.summary.isEmpty
                            ? 'AI đã hiểu câu tìm của bạn.'
                            : 'AI hiểu: ${r.intent.summary}',
                        key: const ValueKey<String>('place_search_ai_summary'),
                        style: text.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 0,
                  children: <Widget>[
                    for (final NoteCategory c in categories)
                      Chip(
                        avatar: Icon(c.icon, size: 16, color: c.color),
                        label: Text(c.label),
                        visualDensity: VisualDensity.compact,
                      ),
                    for (final String k in r.intent.keywords)
                      Chip(
                        label: Text('"$k"'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                TextButton(
                  key: const ValueKey<String>('place_search_back'),
                  onPressed: _resetAi,
                  child: const Text('Về kết quả theo tên'),
                ),
              ],
            ),
          ),
        ),
        if (r.hits.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Không có địa điểm nào thuộc nhóm này quanh bạn trong dữ liệu đã tải.',
              key: const ValueKey<String>('place_search_ai_empty'),
              style: text.bodyMedium,
            ),
          ),
        for (final IntentHit hit in r.hits)
          ListTile(
            key: ValueKey<String>('intent_hit_${hit.place.id}'),
            leading: _thumb(hit.place),
            title: Text(
              hit.place.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              <String>[
                hit.place.category.label,
                if (hit.distanceM != null)
                  'cách ${formatDistance(hit.distanceM!)}',
                if (hit.myRating != null) 'bạn chấm ${hit.myRating}★',
              if (hit.reasons.isNotEmpty) hit.reasons.first,
              ].join(' · '),
            ),
            onTap: () => _selectIntent(hit, r.intent),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            r.intent.quality && !anyRated
                ? 'Chưa có dữ liệu đánh giá chất lượng cho các nơi này, nên xếp theo khoảng cách và sở thích của '
                      'bạn. AI chỉ giúp hiểu câu tìm, không đánh giá quán.'
                : 'AI chỉ giúp hiểu câu tìm; việc chọn và xếp hạng địa điểm chạy trên máy bạn, dựa trên khoảng '
                      'cách, sở thích và điểm bạn đã chấm.',
            key: const ValueKey<String>('place_search_ai_note'),
            style: text.bodySmall,
          ),
        ),
      ],
    );
  }
}
