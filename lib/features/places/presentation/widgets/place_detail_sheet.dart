import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../directions/presentation/widgets/directions_buttons.dart';
import '../../../journey/presentation/journey_format.dart';
import '../../../notes/presentation/cubit/notes_cubit.dart';
import '../../../notes/presentation/note_category_style.dart';
import '../../../recommendation/presentation/recommendation_text.dart';
import '../../domain/entities/ai_suggestion.dart';
import '../ai_note_params.dart';

Future<void> showPlaceDetailSheet(BuildContext context, AiSuggestion s) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    barrierColor: Colors.black26,
    builder: (BuildContext sheetContext) => PlaceDetailSheet(suggestion: s),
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

  Future<void> _save() async {
    final NotesCubit notes = context.read<NotesCubit>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final String? error = await notes.create(noteParamsFromSuggestion(widget.suggestion));
    if (!mounted) return;
    if (error == null) setState(() => _saved = true);
    messenger.showSnackBar(SnackBar(
      content: Text(error ?? 'Đã lưu "${widget.suggestion.place.name}" thành ghi chú'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AiSuggestion s = widget.suggestion;
    final TextTheme text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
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
              Chip(
                avatar: const Icon(Icons.auto_awesome, size: 16),
                label: Text('Độ phù hợp ${scorePercent(s.score)}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Vì sao AI gợi ý', style: text.titleSmall),
          const SizedBox(height: 4),
          Text(s.reason),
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
            'Dữ liệu từ OpenStreetMap, có thể chưa chính xác. AI không biết giờ mở cửa, '
            'giá hay đánh giá của địa điểm.',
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
                onRouteRequested: () => Navigator.of(context).pop(),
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