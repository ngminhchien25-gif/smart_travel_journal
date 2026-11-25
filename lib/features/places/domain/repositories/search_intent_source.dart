import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/search_intent.dart';

abstract interface class SearchIntentSource {
  /// Nhờ AI hiểu ý định của câu tìm. Chỉ câu tìm được gửi đi, không kèm vị trí hay dữ liệu cá nhân khác.
  Future<Either<Failure, SearchIntent>> fetch(String query);
}
