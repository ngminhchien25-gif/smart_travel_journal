import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../directions/presentation/widgets/directions_buttons.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../../recommendation/presentation/recommendation_text.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../../domain/entities/place_event.dart';
import '../ai_note_params.dart';
import '../place_tracking.dart';
import 'place_photo_view.dart';

Future<void> showPlaceDetailSheet(BuildContext context, AiSuggestion s) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    barrierColor: Colors.black26,
    builder: (BuildContext sheetContext) =>
        withPlacePhotos(PlaceDetailSheet(suggestion: s)),
  );
}

class PlaceDetailSheet extends StatefulWidget {
  const PlaceDetailSheet({super.key, required this.suggestion});

  final AiSuggestion suggestion;

  @override
  State<PlaceDetailSheet> createState() => _PlaceDetailSheetState();
}

class _PlaceDetailSheetState extends State<PlaceDetailSheet> {
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    // Mở chi tiết là tín hiệu người dùng quan tâm tới địa điểm (từ gợi ý AI, từ bản đồ hay từ kết quả tìm kiếm).
    trackPlace(widget.suggestion.place.id, PlaceEventType.open);
    requestPlacePhotos(<String>[widget.suggestion.place.id]);
  }

  Future<void> _save() async {
    final NotesCubit notes = context.read<NotesCubit>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final String? error = await notes.create(noteParamsFromSuggestion(widget.suggestion));
    if (!mounted) return;
    if (error == null) {
      setState(() => _saved = true);
      trackPlace(widget.suggestion.place.id, PlaceEventType.save);
    }
    messenger.showSnackBar(SnackBar(
      content: Text(error ?? 'Đã lưu "${widget.suggestion.place.name}" thành ghi chú'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AiSuggestion s = widget.suggestion;
    final TextTheme text = Theme.of(context).textTheme;
    // score = 0: địa điểm mở từ bản đồ hoặc từ tìm kiếm, không phải do AI gợi ý.
    final bool fromAi = s.score > 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PlacePhotoView(
            placeId: s.place.id,
            width: double.infinity,
            height: 180,
            radius: 12,
            collapseWhenEmpty: true,
            fallback: const SizedBox.shrink(),
          ),
          Row(
            children: <Widget>[
              Icon(s.place.category.icon, color: s.place.category.color),
              const SizedBox(width: 8),
              Expanded(child: Text(s.place.name, style: text.titleLarge)),
            ],
          ),
          const SizedBox(height: 4),
          Text(s.place.category.label, style: text.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: <Widget>[
              Chip(
                avatar: const Icon(Icons.near_me, size: 16),
                label: Text('Cách ${formatDistance(s.distanceM)}'),
                visualDensity: VisualDensity.compact,
              ),
              if (fromAi)
                Chip(
                  avatar: const Icon(Icons.auto_awesome, size: 16),
                  label: Text('Độ phù hợp ${scorePercent(s.score)}'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (fromAi) ...<Widget>[
            Text('Vì sao AI gợi ý', style: text.titleSmall),
            const SizedBox(height: 4),
          ],
          Text(s.reason),
          if (s.bestFor != null) ...<Widget>[
            const SizedBox(height: 12),
            Text('Phù hợp với', style: text.titleSmall),
            const SizedBox(height: 4),
            Text(s.bestFor!),
          ],
          if (s.tip != null) ...<Widget>[
            const SizedBox(height: 12),
            Text('Gợi ý', style: text.titleSmall),
            const SizedBox(height: 4),
            Text(s.tip!),
          ],
          const SizedBox(height: 12),
          Text(
            fromAi
                ? 'Dữ liệu từ OpenStreetMap, có thể chưa chính xác. AI không biết giờ mở cửa, '
                    'giá hay đánh giá của địa điểm.'
                : 'Dữ liệu từ OpenStreetMap, có thể chưa chính xác.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              DirectionsButtons(
                destination: s.place.position,
                name: s.place.name,
                onRouteRequested: () {
                  trackPlace(s.place.id, PlaceEventType.directions);
                  Navigator.of(context).pop();
                },
              ),
              TextButton.icon(
                key: const ValueKey<String>('place_save'),
                onPressed: _saved ? null : _save,
                icon: Icon(_saved ? Icons.check : Icons.bookmark_add_outlined),
                label: Text(_saved ? 'Đã lưu' : 'Lưu thành ghi chú'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
