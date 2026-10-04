import '../../../core/error/failures.dart';
class NoteValidator {
  const NoteValidator._();

  static const int maxTitleLength = 120; 
  static const int maxImages = 5;
  static Failure? validate({
    required String title,
    required int? rating,
    required List<String> imagePaths,
  }) {
    final String t = title.trim();
    if (t.isEmpty) return const ValidationFailure('Tiêu đề không được để trống');
    if (t.length > maxTitleLength) {
      return const ValidationFailure('Tiêu đề tối đa 120 ký tự');
    }
    if (rating != null && (rating < 1 || rating > 5)) {
      return const ValidationFailure('Điểm phải từ 1 đến 5');
    }
    if (imagePaths.length > maxImages) {
      return const ValidationFailure('Tối đa 5 ảnh cho mỗi ghi chú');
    }
    return null;
  }
}