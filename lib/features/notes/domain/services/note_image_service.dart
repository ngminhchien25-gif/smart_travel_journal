import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
enum ImageSourceKind { camera, gallery }

abstract class NoteImageService {
  Future<Either<Failure, String?>> pick(ImageSourceKind source);

  Future<void> delete(String path);
}