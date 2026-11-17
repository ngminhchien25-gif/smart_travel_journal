import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/place_photo.dart';
import '../cubit/place_photos_cubit.dart';

Future<void> showPhotoCredit(BuildContext context, PlacePhoto photo) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('Nguồn ảnh'),
      content: SelectableText('${photo.attribution}\n${photo.pageUrl}'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}

/// Ảnh vuông của một địa điểm kèm dòng ghi công; chưa có ảnh thì hiện [fallback] (ví dụ biểu tượng danh mục).
/// Chạm vào dòng ghi công để xem tên tác giả và trang gốc. Cần PlacePhotosCubit ở phía trên cây giao diện.
class PlacePhotoView extends StatelessWidget {
  const PlacePhotoView({
    super.key,
    required this.placeId,
    required this.fallback,
    this.size = 72,
    this.radius = 12,
  });

  final String placeId;
  final Widget fallback;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<PlacePhotosCubit, PlacePhotosState, PlacePhoto?>(
      selector: (PlacePhotosState s) => s.resolved[placeId],
      builder: (BuildContext context, PlacePhoto? photo) {
        if (photo == null) {
          return SizedBox(width: size, height: size, child: fallback);
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Image.network(
                  photo.thumbUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (BuildContext _, Object __, StackTrace? ___) => fallback,
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: InkWell(
                    key: const ValueKey<String>('photo_credit'),
                    onTap: () => showPhotoCredit(context, photo),
                    child: Container(
                      color: Colors.black54,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                      child: Text(
                        '${photo.license} · Commons',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
