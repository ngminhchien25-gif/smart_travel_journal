import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/dio_failure.dart';
import '../../../notes/domain/entities/note.dart';
import '../../domain/entities/sync_models.dart';
import '../../domain/sync_ports.dart';
import '../sync_dto.dart';

class SyncRemoteDataSource implements SyncRemote {
  SyncRemoteDataSource(this._dio);

  final Dio _dio;

  @override
  Future<Either<Failure, List<PushResultItem>>> push(List<Note> notes) async {
    try {
      final Response<dynamic> res = await _dio.post<dynamic>(
        '/sync/push',
        data: <String, dynamic>{'notes': notes.map(noteToSyncJson).toList()},
      );
      return Right<Failure, List<PushResultItem>>(parsePushResults(res.data));
    } on DioException catch (e) {
      return Left<Failure, List<PushResultItem>>(failureFromDio(e));
    } on FormatException {
      return const Left<Failure, List<PushResultItem>>(
        ServerFailure('Phản hồi đồng bộ không hợp lệ'),
      );
    }
  }

  @override
  Future<Either<Failure, PullPage>> pull({String? cursor, int limit = 200}) async {
    try {
      final Response<dynamic> res = await _dio.get<dynamic>(
        '/sync/pull',
        queryParameters: <String, dynamic>{
          'limit': limit,
          if (cursor != null) 'cursor': cursor,
        },
      );
      return Right<Failure, PullPage>(parsePullPage(res.data));
    } on DioException catch (e) {
      return Left<Failure, PullPage>(failureFromDio(e));
    } on FormatException {
      return const Left<Failure, PullPage>(
        ServerFailure('Phản hồi đồng bộ không hợp lệ'),
      );
    }
  }
}