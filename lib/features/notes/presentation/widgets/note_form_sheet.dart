import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/note.dart';
import '../../domain/entities/note_category.dart';
import '../../domain/note_validator.dart';
import '../../domain/services/note_image_service.dart';
import '../../domain/usecases/create_note.dart';
import '../cubit/notes_cubit.dart';
import '../note_category_style.dart';
import 'note_image_view.dart';

Future<void> showNoteFormSheet(
  BuildContext context,
  LatLng position, {
  String? journeyId,
}) =>
    _show(context, NoteFormSheet(position: position, journeyId: journeyId));

Future<void> showNoteEditSheet(BuildContext context, Note note) =>
    _show(context, NoteFormSheet(position: note.position, note: note));

Future<void> _show(BuildContext context, Widget sheet) {
  final NotesCubit cubit = context.read<NotesCubit>();
  final NoteImageService images = context.read<NoteImageService>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => BlocProvider<NotesCubit>.value(
      value: cubit,
      child: RepositoryProvider<NoteImageService>.value(
        value: images,
        child: sheet,
      ),
    ),
  );
}

class NoteFormSheet extends StatefulWidget {
  const NoteFormSheet({
    super.key,
    required this.position,
    this.note,
    this.journeyId,
  });

  final LatLng position;

  final Note? note;

  final String? journeyId;

  @override
  State<NoteFormSheet> createState() => _NoteFormSheetState();
}

class _NoteFormSheetState extends State<NoteFormSheet> {
  late final TextEditingController _title;
  late final TextEditingController _content;
  late final NoteImageService _imageService;
  late NoteCategory _category;
  late int? _rating;
  late bool _isPublic;
  late final List<String> _images;

  final Set<String> _newlyPicked = <String>{};

  final Set<String> _removedOriginals = <String>{};

  bool _saving = false;
  bool _saved = false;
  String? _error;

  bool get _isEdit => widget.note != null;

  @override
  void initState() {
    super.initState();
    final Note? n = widget.note;
    _imageService = context.read<NoteImageService>();
    _title = TextEditingController(text: n?.title ?? '');
    _content = TextEditingController(text: n?.content ?? '');
    _category = n?.category ?? NoteCategory.other;
    _rating = n?.rating;
    _isPublic = n?.isPublic ?? false;
    _images = List<String>.of(n?.imagePaths ?? const <String>[]);
  }

  @override
  void dispose() {
    if (!_saved) {
      for (final String p in _newlyPicked) {
        _imageService.delete(p);
      }
    }
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _addImage() async {
    final ImageSourceKind? source = await showModalBottomSheet<ImageSourceKind>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(ctx, ImageSourceKind.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Thư viện'),
              onTap: () => Navigator.pop(ctx, ImageSourceKind.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final result = await _imageService.pick(source);
    final String? path = result.fold((_) => null, (String? p) => p);

    if (!mounted) {
      if (path != null) _imageService.delete(path);
      return;
    }
    result.fold(
      (f) => setState(() => _error = f.message),
      (String? p) {
        if (p == null) return;
        setState(() {
          _error = null;
          _images.add(p);
          _newlyPicked.add(p);
        });
      },
    );
  }

  void _removeImage(String path) {
    setState(() => _images.remove(path));
    if (_newlyPicked.remove(path)) {
      _imageService.delete(path); 
    } else {
      _removedOriginals.add(path); 
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final NotesCubit cubit = context.read<NotesCubit>();
    final String content = _content.text.trim();

    final String? error = _isEdit
        ? await cubit.update(widget.note!.copyWith(
            title: _title.text,
            content: content.isEmpty ? null : content,
            clearContent: content.isEmpty,
            category: _category,
            rating: _rating,
            clearRating: _rating == null,
            isPublic: _isPublic,
            imagePaths: List<String>.of(_images),
          ))
        : await cubit.create(CreateNoteParams(
            title: _title.text,
            content: content,
            category: _category,
            rating: _rating,
            isPublic: _isPublic,
            position: widget.position,
            imagePaths: List<String>.of(_images),
            journeyId: widget.journeyId,
          ));

    if (!mounted) return;
    if (error == null) {
      _saved = true;
      for (final String p in _removedOriginals) {
        _imageService.delete(p);
      }
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _isEdit ? 'Sửa ghi chú' : 'Ghi chú mới',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.position.latitude.toStringAsFixed(5)}, '
              '${widget.position.longitude.toStringAsFixed(5)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!_isEdit && widget.journeyId != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.route, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      'Sẽ gắn vào hành trình đang ghi',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              maxLength: NoteValidator.maxTitleLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Tiêu đề',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (final NoteCategory c in NoteCategory.values)
                  ChoiceChip(
                    avatar: Icon(c.icon, size: 16),
                    label: Text(c.label),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _category = c),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _content,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Nội dung',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            _ImageStrip(
              images: _images,
              onAdd: _addImage,
              onRemove: _removeImage,
            ),
            const SizedBox(height: 8),
            _RatingRow(
              value: _rating,
              onChanged: (int? v) => setState(() => _rating = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Công khai'),
              subtitle: const Text('Tắt = chỉ mình bạn thấy'),
              value: _isPublic,
              onChanged: (bool v) => setState(() => _isPublic = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Lưu'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageStrip extends StatelessWidget {
  const _ImageStrip({
    required this.images,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> images;
  final VoidCallback onAdd;
  final void Function(String path) onRemove;

  static const double _tile = 80;

  @override
  Widget build(BuildContext context) {
    final bool canAdd = images.length < NoteValidator.maxImages;
    return SizedBox(
      height: _tile,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: <Widget>[
          for (final String p in images)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: <Widget>[
                  GestureDetector(
                    onTap: () => showImageViewer(context, p),
                    child: NoteImageView(path: p, size: _tile),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: InkWell(
                      onTap: () => onRemove(p),
                      child: Tooltip(
                        message: 'Xóa ảnh',
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          padding: const EdgeInsets.all(2),
                          child: const Icon(Icons.close,
                              size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (canAdd)
            Tooltip(
              message: 'Thêm ảnh',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onAdd,
                child: Container(
                  width: _tile,
                  height: _tile,
                  decoration: BoxDecoration(
                    border: Border.all(color: Theme.of(context).dividerColor),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const Icon(Icons.add_a_photo_outlined),
                      Text(
                        '${images.length}/${NoteValidator.maxImages}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        const Text('Đánh giá'),
        const SizedBox(width: 8),
        for (int i = 1; i <= 5; i++)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '$i sao',
            icon: Icon(
              (value ?? 0) >= i ? Icons.star : Icons.star_border,
              color: Colors.amber,
            ),
            onPressed: () => onChanged(value == i ? null : i),
          ),
      ],
    );
  }
}