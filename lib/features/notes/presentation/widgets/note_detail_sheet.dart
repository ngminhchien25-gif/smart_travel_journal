import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/note.dart';
import '../cubit/notes_cubit.dart';
import '../note_category_style.dart';

Future<void> showNoteDetailSheet(BuildContext context, Note note) {
  final NotesCubit cubit = context.read<NotesCubit>();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => BlocProvider<NotesCubit>.value(
      value: cubit,
      child: NoteDetailSheet(note: note),
    ),
  );
}

class NoteDetailSheet extends StatelessWidget {
  const NoteDetailSheet({super.key, required this.note});

  final Note note;

  Future<void> _confirmDelete(BuildContext context) async {
    final NotesCubit cubit = context.read<NotesCubit>();
    final NavigatorState nav = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Xóa ghi chú?'),
        content: Text('"${note.title}" sẽ bị xóa.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true) return;

    final String? error = await cubit.delete(note.id);
    nav.pop();
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(note.category.icon, color: note.category.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(note.title, style: Theme.of(context).textTheme.titleLarge),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(note.category.label, style: Theme.of(context).textTheme.bodySmall),
          if (note.rating != null) ...<Widget>[
            const SizedBox(height: 8),
            Row(children: <Widget>[
              for (int i = 1; i <= 5; i++)
                Icon(i <= note.rating! ? Icons.star : Icons.star_border,
                    size: 20, color: Colors.amber),
            ]),
          ],
          if (note.content != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(note.content!),
          ],
          const SizedBox(height: 12),
          Row(children: <Widget>[
            Icon(note.isPublic ? Icons.public : Icons.lock_outline, size: 16),
            const SizedBox(width: 4),
            Text(note.isPublic ? 'Công khai' : 'Riêng tư'),
            const Spacer(),
            Icon(note.isSynced ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, size: 16),
            const SizedBox(width: 4),
            Text(note.isSynced ? 'Đã đồng bộ' : 'Chờ đồng bộ'),
          ]),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _confirmDelete(context),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa'),
            ),
          ),
        ],
      ),
    );
  }
}