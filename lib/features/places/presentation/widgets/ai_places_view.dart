import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../directions/presentation/widgets/directions_buttons.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../notes/domain/entities/note_category.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../../recommendation/presentation/recommendation_text.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/entities/place_event.dart';
import '../ai_note_params.dart';
import '../ai_places_summary.dart';
import '../cubit/ai_places_cubit.dart';
import '../cubit/ai_places_state.dart';
import '../place_tracking.dart';
import 'place_photo_view.dart';

class AiPlacesView extends StatefulWidget {
  const AiPlacesView({super.key, required this.onSelectPlace});

  final void Function(AiSuggestion place) onSelectPlace;

  @override
  State<AiPlacesView> createState() => _AiPlacesViewState();
}

class _AiPlacesViewState extends State<AiPlacesView> {
  /// Số địa điểm đầu danh sách được xin ảnh. Ảnh đã tìm được thì lưu ở máy chủ nên các lần sau không tốn công.
  static const int _photoLookups = 20;

  final Set<String> _saved = <String>{};

  NoteCategory? _category;

  /// Danh sách (theo mã địa điểm) đã được ghi lượt xem và xin ảnh, để không làm lại mỗi lần dựng giao diện.
  String _seenSignature = '';

  Future<void> _save(AiSuggestion s) async {
    final NotesCubit notes = context.read<NotesCubit>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final String? error = await notes.create(noteParamsFromSuggestion(s));
    if (!mounted) return;
    if (error == null) {
      setState(() => _saved.add(s.place.id));
      trackPlace(s.place.id, PlaceEventType.save);
    }
    messenger.showSnackBar(SnackBar(
      content: Text(error ?? 'Đã lưu "${s.place.name}" thành ghi chú'),
    ));
  }

  /// Khi một danh sách kết quả mới hiện ra: ghi lượt xem cho từng địa điểm (bộ ghi tự bỏ lượt lặp lại trong
  /// 10 phút) và xin ảnh cho các địa điểm đầu danh sách.
  void _onResultsShown(List<AiSuggestion> items) {
    final List<String> ids = <String>[for (final AiSuggestion i in items) i.place.id];
    final String signature = ids.join(',');
    if (signature == _seenSignature) return;
    _seenSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      requestPlacePhotos(ids.take(_photoLookups));
      for (final String id in ids) {
        trackPlace(id, PlaceEventType.impression);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AiPlacesCubit, AiPlacesState>(
      builder: (BuildContext context, AiPlacesState s) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                children: <Widget>[
                  for (final double r in AiPlacesCubit.radiusOptions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(radiusLabel(r)),
                        selected: s.radiusM == r,
                        onSelected: (_) =>
                            context.read<AiPlacesCubit>().setRadius(r),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: _buildBody(context, s)),
          ],
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, AiPlacesState s) {
    switch (s.status) {
      case AiPlacesStatus.idle:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.auto_awesome, size: 40),
                const SizedBox(height: 12),
                const Text(
                  'AI chọn trong các địa điểm thật quanh bạn (dữ liệu OpenStreetMap) và giải thích vì sao.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Chỉ gửi tên, loại và khoảng cách của địa điểm; không gửi vị trí hay nội dung ghi chú của bạn.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey<String>('ai_generate'),
                  onPressed: () => context.read<AiPlacesCubit>().generate(),
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Gợi ý bằng AI'),
                ),
              ],
            ),
          ),
        );

      case AiPlacesStatus.loading:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('AI đang chọn địa điểm...'),
            ],
          ),
        );

      case AiPlacesStatus.failure:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  s.errorMessage ?? 'Không lấy được gợi ý từ AI',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const ValueKey<String>('ai_retry'),
                  onPressed: () => context.read<AiPlacesCubit>().generate(),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        );

      case AiPlacesStatus.success:
        if (s.items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    s.radiusM >= AiPlacesCubit.radiusOptions.last
                        ? 'AI không tìm thấy địa điểm phù hợp trong ${radiusLabel(s.radiusM)} quanh đây.'
                        : 'AI không tìm thấy địa điểm phù hợp quanh đây.\nThử tăng bán kính.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const ValueKey<String>('ai_refresh'),
                    onPressed: () =>
                        context.read<AiPlacesCubit>().generate(forceRefresh: true),
                    child: const Text('Làm mới'),
                  ),
                ],
              ),
            ),
          );
        }
        _onResultsShown(s.items);
        return _buildResults(context, s);
    }
  }

  Widget _buildResults(BuildContext context, AiPlacesState s) {
    final List<CategoryGroup> groups = groupByCategory(s.items);
    final NoteCategory? active =
        groups.any((CategoryGroup g) => g.category == _category) ? _category : null;
    final List<CategoryGroup> shown = active == null
        ? groups
        : groups.where((CategoryGroup g) => g.category == active).toList();
    final TextTheme text = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        if (s.expandedFromM != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Không có gợi ý mới trong ${radiusLabel(s.expandedFromM!)}, '
              'đã mở rộng lên ${radiusLabel(s.radiusM)}.',
              key: const ValueKey<String>('ai_expanded_note'),
              style: text.bodySmall,
            ),
          ),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Tạo lúc ${formatTime(s.items.first.generatedAt.toLocal())}',
                style: text.bodySmall,
              ),
            ),
            TextButton.icon(
              key: const ValueKey<String>('ai_refresh'),
              onPressed: () =>
                  context.read<AiPlacesCubit>().generate(forceRefresh: true),
              icon: const Icon(Icons.refresh),
              label: const Text('Làm mới'),
            ),
          ],
        ),
        Text(
          suggestionSummary(s.items),
          key: const ValueKey<String>('ai_summary'),
          style: text.bodyMedium,
        ),
        if (groups.length > 1) ...<Widget>[
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Tất cả'),
                    selected: active == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                ),
                for (final CategoryGroup g in groups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(g.category.icon, size: 18, color: g.category.color),
                      label: Text('${g.category.label} · ${g.items.length}'),
                      selected: active == g.category,
                      onSelected: (_) => setState(() => _category = g.category),
                    ),
                  ),
              ],
            ),
          ),
        ],
        for (final CategoryGroup g in shown) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Row(
              children: <Widget>[
                Icon(g.category.icon, size: 20, color: g.category.color),
                const SizedBox(width: 8),
                Text('${g.category.label} (${g.items.length})',
                    style: text.titleSmall),
              ],
            ),
          ),
          for (final AiSuggestion item in g.items) _buildCard(context, item),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Gợi ý do AI tạo từ dữ liệu OpenStreetMap nên có thể chưa chính xác. '
            'AI không biết giờ mở cửa, giá hay đánh giá của địa điểm.',
            style: text.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _buildCard(BuildContext context, AiSuggestion item) {
    final bool saved = _saved.contains(item.place.id);
    final TextTheme text = Theme.of(context).textTheme;
    return Card(
      key: ValueKey<String>('ai_place_${item.place.id}'),
      child: InkWell(
        // Chạm vào thẻ mở chi tiết địa điểm; lượt mở được ghi ở chính màn chi tiết.
        onTap: () {
          Navigator.of(context).pop();
          widget.onSelectPlace(item);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  // Có ảnh thì ảnh thay biểu tượng; chưa có thì giữ biểu tượng như trước.
                  PlacePhotoView(
                    placeId: item.place.id,
                    size: 52,
                    radius: 8,
                    wrapFallback: false,
                    fallback: Icon(item.place.category.icon, color: item.place.category.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                  ),
                  Text(scorePercent(item.score), style: text.titleSmall),
                ],
              ),
              const SizedBox(height: 2),
              Text('Cách ${formatDistance(item.distanceM)}', style: text.bodySmall),
              const SizedBox(height: 6),
              Text(item.reason),
              if (item.bestFor != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Phù hợp: ${item.bestFor}', style: text.bodySmall),
                ),
              if (item.tip != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    item.tip!,
                    style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  DirectionsButtons(
                    key: ValueKey<String>('ai_route_${item.place.id}'),
                    destination: item.place.position,
                    name: item.place.name,
                    onRouteRequested: () {
                      trackPlace(item.place.id, PlaceEventType.directions);
                      Navigator.of(context).pop();
                    },
                    onViewOnMap: () {
                      Navigator.of(context).pop();
                      widget.onSelectPlace(item);
                    },
                  ),
                  TextButton.icon(
                    key: ValueKey<String>('ai_save_${item.place.id}'),
                    onPressed: saved ? null : () => _save(item),
                    icon: Icon(saved ? Icons.check : Icons.bookmark_add_outlined),
                    label: Text(saved ? 'Đã lưu' : 'Lưu thành ghi chú'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
