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

/// Ảnh của một địa điểm kèm dòng ghi công. Chưa có ảnh (hoặc không có PlacePhotosCubit phía trên cây giao diện)
/// thì hiện [fallback]:
/// - mặc định [fallback] được đặt trong khung [width] x [height] (mặc định [size] x [size]);
/// - [wrapFallback] = false: trả nguyên [fallback], không ép kích thước (ví dụ một biểu tượng nhỏ);
/// - [collapseWhenEmpty] = true: không chiếm chỗ khi chưa có ảnh.
/// Chạm vào dòng ghi công để xem tên tác giả và trang gốc.
class PlacePhotoView extends StatelessWidget {
  const PlacePhotoView({
    super.key,
    required this.placeId,
    required this.fallback,
    this.size = 72,
    this.width,
    this.height,
    this.radius = 12,
    this.wrapFallback = true,
    this.collapseWhenEmpty = false,
  });

  final String placeId;
  final Widget fallback;
  final double size;
  final double? width;
  final double? height;
  final double radius;
  final bool wrapFallback;
  final bool collapseWhenEmpty;

  Widget _empty(double w, double h) {
    if (collapseWhenEmpty) return const SizedBox.shrink();
    return wrapFallback ? SizedBox(width: w, height: h, child: fallback) : fallback;
  }

  PlacePhotosCubit? _cubit(BuildContext context) {
    try {
      return BlocProvider.of<PlacePhotosCubit>(context, listen: false);
    } on Object {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final double w = width ?? size;
    final double h = height ?? size;
    final PlacePhotosCubit? cubit = _cubit(context);
    if (cubit == null) return _empty(w, h);

    return BlocSelector<PlacePhotosCubit, PlacePhotosState, PlacePhoto?>(
      bloc: cubit,
      selector: (PlacePhotosState s) => s.resolved[placeId],
      builder: (BuildContext context, PlacePhoto? photo) {
        if (photo == null) return _empty(w, h);
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Image.network(
                  photo.thumbUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (BuildContext _, Object __, StackTrace? ___) =>
                      ColoredBox(color: Colors.black12, child: fallback),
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
