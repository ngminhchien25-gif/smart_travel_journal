import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../directions/presentation/widgets/directions_buttons.dart';
import '../../domain/entities/note.dart';
import '../cubit/notes_cubit.dart';
import '../note_category_style.dart';
import 'note_form_sheet.dart';
import 'note_image_view.dart';

Future<void> showNoteDetailSheet(BuildContext context, Note note) {
  final NotesCubit cubit = context.read<NotesCubit>();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => BlocProvider<NotesCubit>.value(
      value: cubit,
      child: NoteDetailSheet(
        note: note,
        onEdit: () {
          Navigator.of(sheetContext).pop();
          showNoteEditSheet(context, note);
        },
      ),
    ),
  );
}

class NoteDetailSheet extends StatelessWidget {
  const NoteDetailSheet({super.key, required this.note, this.onEdit});

  final Note note;
  final VoidCallback? onEdit;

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
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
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
    final bool synced = context.select((NotesCubit c) {
      for (final Note n in c.state.notes) {
        if (n.id == note.id) return n.isSynced;
      }
      return note.isSynced;
    });
    return SingleChildScrollView(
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
                child: Text(
                  note.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(note.category.label, style: Theme.of(context).textTheme.bodySmall),
          if (note.rating != null) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                for (int i = 1; i <= 5; i++)
                  Icon(
                    i <= note.rating! ? Icons.star : Icons.star_border,
                    size: 20,
                    color: Colors.amber,
                  ),
              ],
            ),
          ],
          if (note.imagePaths.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: note.imagePaths.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (BuildContext ctx, int i) => GestureDetector(
                  onTap: () => showImageViewer(ctx, note.imagePaths[i]),
                  child: NoteImageView(path: note.imagePaths[i], size: 96),
                ),
              ),
            ),
          ],
          if (note.content != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(note.content!),
          ],
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Icon(note.isPublic ? Icons.public : Icons.lock_outline, size: 16),
              const SizedBox(width: 4),
              Text(note.isPublic ? 'Công khai' : 'Riêng tư'),
              const Spacer(),
              Icon(
                synced ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                size: 16,
              ),
              const SizedBox(width: 4),
              Text(synced ? 'Đã đồng bộ' : 'Chờ đồng bộ'),
            ],
          ),
          const SizedBox(height: 8),
          DirectionsButtons(
            destination: note.position,
            name: note.title,
            onRouteRequested: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              if (onEdit != null)
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Sửa'),
                ),
              TextButton.icon(
                onPressed: () => _confirmDelete(context),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xóa'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}