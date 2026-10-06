import 'dart:io';

import 'package:flutter/services.dart';
import 'package:fpdart/fpdart.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failures.dart';
import '../../domain/services/note_image_service.dart';

class NoteImageServiceImpl implements NoteImageService {
  NoteImageServiceImpl({ImagePicker? picker, String Function()? idGenerator})
      : _picker = picker ?? ImagePicker(),
        _newId = idGenerator ?? (() => const Uuid().v4());

  static const double maxSide = 1280;
  static const int quality = 85;

  final ImagePicker _picker;
  final String Function() _newId;

  @override
  Future<Either<Failure, String?>> pick(ImageSourceKind source) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source == ImageSourceKind.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: maxSide,
        maxHeight: maxSide,
        imageQuality: quality,
      );
      if (picked == null) return const Right<Failure, String?>(null);

      final Directory dir = await _imagesDir();
      final int dot = picked.path.lastIndexOf('.');
      final String ext = dot == -1 ? '.jpg' : picked.path.substring(dot);
      final File dest = File('${dir.path}/${_newId()}$ext');
      await File(picked.path).copy(dest.path);
      return Right<Failure, String?>(dest.path);
    } on PlatformException catch (e) {
      return Left<Failure, String?>(
        CacheFailure('Không truy cập được ảnh: ${e.message ?? e.code}'),
      );
    } on FileSystemException catch (e) {
      return Left<Failure, String?>(
        CacheFailure('Không lưu được ảnh: ${e.message}'),
      );
    }
  }

  @override
  Future<void> delete(String path) async {
    try {
      final File f = File(path);
      if (await f.exists()) await f.delete();
    } on FileSystemException {
    }
  }

  Future<Directory> _imagesDir() async {
    final Directory base = await getApplicationDocumentsDirectory();
    return Directory('${base.path}/note_images').create(recursive: true);
  }
}