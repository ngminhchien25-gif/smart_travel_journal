import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../directions/presentation/widgets/directions_buttons.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../../recommendation/presentation/recommendation_text.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../ai_note_params.dart';
import '../cubit/ai_places_cubit.dart';
import '../cubit/ai_places_state.dart';

class AiPlacesView extends StatefulWidget {
  const AiPlacesView({super.key, required this.onSelectPlace});

  final void Function(AiSuggestion place) onSelectPlace;

  @override
  State<AiPlacesView> createState() => _AiPlacesViewState();
}

class _AiPlacesViewState extends State<AiPlacesView> {
  final Set<String> _saved = <String>{};

  Future<void> _save(AiSuggestion s) async {
    final NotesCubit notes = context.read<NotesCubit>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final String? error = await notes.create(noteParamsFromSuggestion(s));
    if (!mounted) return;
    if (error == null) setState(() => _saved.add(s.place.id));
    messenger.showSnackBar(SnackBar(
      content: Text(error ?? 'Đã lưu "${s.place.name}" thành ghi chú'),
    ));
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
        return ListView(
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            if (s.expandedFromM != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Không có địa điểm nào trong ${radiusLabel(s.expandedFromM!)}, '
                  'đã mở rộng lên ${radiusLabel(s.radiusM)}.',
                  key: const ValueKey<String>('ai_expanded_note'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Tạo lúc ${formatTime(s.items.first.generatedAt.toLocal())}',
                    style: Theme.of(context).textTheme.bodySmall,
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
            for (final AiSuggestion item in s.items) _buildCard(context, item),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Gợi ý do AI tạo từ dữ liệu OpenStreetMap nên có thể chưa chính xác. '
                'AI không biết giờ mở cửa, giá hay đánh giá của địa điểm.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        );
    }
  }

  Widget _buildCard(BuildContext context, AiSuggestion item) {
    final bool saved = _saved.contains(item.place.id);
    return Card(
      key: ValueKey<String>('ai_place_${item.place.id}'),
      child: InkWell(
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
                  Icon(item.place.category.icon, color: item.place.category.color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    scorePercent(item.score),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Cách ${formatDistance(item.distanceM)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Text(item.reason),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  DirectionsButtons(
                    key: ValueKey<String>('ai_route_${item.place.id}'),
                    destination: item.place.position,
                    name: item.place.name,
                    onRouteRequested: () => Navigator.of(context).pop(),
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