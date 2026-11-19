import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/di/injection_container.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../data/place_search_service.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/entities/place_event.dart';
import '../../domain/place_search_index.dart';
import '../place_tracking.dart';
import 'place_photo_view.dart';

typedef PlaceSearchFn = List<SearchHit> Function(String query);

/// Mở ô tìm địa điểm theo tên (không cần mạng). Chọn một kết quả thì đóng ô và gọi [onSelectPlace].
Future<void> showPlaceSearchSheet(
  BuildContext context, {
  required LatLng? origin,
  required void Function(AiSuggestion place) onSelectPlace,
}) {
  final PlaceSearchService? service =
      sl.isRegistered<PlaceSearchService>() ? sl<PlaceSearchService>() : null;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) {
      final Size screen = MediaQuery.of(ctx).size;
      final double inset = MediaQuery.of(ctx).viewInsets.bottom;
      // Bàn phím mở thì thu nhỏ ô để không tràn màn hình.
      final double height = math.max(240, math.min(screen.height * 0.8, screen.height - inset - 120));
      return withPlacePhotos(
        Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: SizedBox(
            height: height,
            child: PlaceSearchView(
              search: (String q) => service == null
                  ? const <SearchHit>[]
                  : service.search(q, near: origin, limit: 30),
              onSelectPlace: onSelectPlace,
              onSearched: (String q, int n) => trackSearch(query: q, resultCount: n),
              onResultTap: (String id) => trackPlace(id, PlaceEventType.searchClick),
            ),
          ),
        ),
      );
    },
  );
}

/// Ô nhập và danh sách kết quả. Tách riêng khỏi bottom sheet để kiểm thử được.
/// - Tìm sau [searchDelay] kể từ lần gõ cuối.
/// - Ghi nhận một lần tìm (qua [onSearched]) khi người dùng ngừng gõ [logDelay], bấm vào kết quả hoặc đóng ô,
///   chứ không ghi từng phím; câu tìm dưới 2 ký tự không được ghi.
class PlaceSearchView extends StatefulWidget {
  const PlaceSearchView({
    super.key,
    required this.search,
    required this.onSelectPlace,
    this.onSearched,
    this.onResultTap,
    this.searchDelay = const Duration(milliseconds: 250),
    this.logDelay = const Duration(milliseconds: 1500),
  });

  final PlaceSearchFn search;
  final void Function(AiSuggestion place) onSelectPlace;
  final void Function(String query, int resultCount)? onSearched;
  final void Function(String placeId)? onResultTap;
  final Duration searchDelay;
  final Duration logDelay;

  @override
  State<PlaceSearchView> createState() => _PlaceSearchViewState();
}

class _PlaceSearchViewState extends State<PlaceSearchView> {
  static const int _photoLookups = 8;

  final TextEditingController _controller = TextEditingController();
  Timer? _searchTimer;
  Timer? _logTimer;

  String _query = '';
  List<SearchHit> _hits = const <SearchHit>[];

  String? _pendingQuery;
  int _pendingCount = 0;
  List<String> _pendingPhotoIds = const <String>[];

  @override
  void dispose() {
    _searchTimer?.cancel();
    _flushLog();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(widget.searchDelay, () => _run(value));
  }

  void _run(String value) {
    final String q = value.trim();
    final List<SearchHit> hits = q.isEmpty ? const <SearchHit>[] : widget.search(q);
    setState(() {
      _query = q;
      _hits = hits;
    });
    _logTimer?.cancel();
    if (q.length >= 2) {
      _pendingQuery = q;
      _pendingCount = hits.length;
      _pendingPhotoIds = <String>[for (final SearchHit h in hits.take(_photoLookups)) h.place.id];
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

  void _select(SearchHit hit) {
    _flushLog();
    widget.onResultTap?.call(hit.place.id);
    final String query = _query;
    Navigator.of(context).pop();
    widget.onSelectPlace(AiSuggestion(
      place: hit.place,
      distanceM: hit.distanceM ?? 0,
      score: 0,
      reason: 'Kết quả tìm kiếm "$query".',
      generatedAt: DateTime.now().toUtc(),
    ));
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
        const SizedBox(height: 8),
        Expanded(child: _body(context, text)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text('Dữ liệu địa điểm © OpenStreetMap contributors', style: text.bodySmall),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, TextTheme text) {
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
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Không tìm thấy "$_query" trong dữ liệu địa điểm của ứng dụng (khu vực đã tải sẵn).',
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
          leading: PlacePhotoView(
            placeId: hit.place.id,
            size: 48,
            radius: 8,
            fallback: Center(child: Icon(c.icon, color: c.color)),
          ),
          title: Text(hit.place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(d == null ? c.label : '${c.label} · cách ${formatDistance(d)}'),
          onTap: () => _select(hit),
        );
      },
    );
  }
}
