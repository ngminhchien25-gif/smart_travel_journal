import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive/hive.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/recommendation/data/datasources/interaction_local_data_source.dart';
import 'package:smart_travel_journal/features/recommendation/data/models/interaction_model.dart';
import 'package:smart_travel_journal/features/recommendation/data/models/interaction_model_adapter.dart';
import 'package:smart_travel_journal/features/recommendation/data/recommendation_boxes.dart';
import 'package:smart_travel_journal/features/recommendation/data/repositories/recommendation_feedback_repository_impl.dart';

T unwrap<T>(Either<Failure, T> e) =>
    e.fold<T>((Failure f) => fail('Mong đợi Right, nhận Left($f)'), (T v) => v);

void main() {
  late Directory dir;
  late Box<InteractionModel> box;
  late InteractionLocalDataSourceImpl local;
  late RecommendationFeedbackRepositoryImpl repo;

  setUpAll(() => Hive.registerAdapter(InteractionModelAdapter()));

  Future<void> openAll() async {
    box = await Hive.openBox<InteractionModel>(RecommendationBoxes.interactions);
    local = InteractionLocalDataSourceImpl(box);
    repo = RecommendationFeedbackRepositoryImpl(local);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('interactions_hive_test');
    Hive.init(dir.path);
    await openAll();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  final DateTime day10 = DateTime.utc(2026, 10, 10);

  test('dismiss rồi dismissedSince trả đúng id', () async {
    unwrap(await repo.dismiss('n1', day10));
    final Set<String> ids =
        unwrap(await repo.dismissedSince(day10.subtract(const Duration(days: 1))));
    expect(ids, <String>{'n1'});
  });

  test('chưa bỏ qua gì: rỗng', () async {
    expect(unwrap(await repo.dismissedSince(day10)), isEmpty);
  });

  test('chỉ tính các lần bỏ qua từ mốc thời gian trở đi (biên được tính)', () async {
    unwrap(await repo.dismiss('cu', day10.subtract(const Duration(days: 40))));
    unwrap(await repo.dismiss('dung-bien', day10.subtract(const Duration(days: 30))));
    unwrap(await repo.dismiss('moi', day10));

    final Set<String> ids = unwrap(
        await repo.dismissedSince(day10.subtract(const Duration(days: 30))));
    expect(ids, <String>{'dung-bien', 'moi'});
  });

  test('bỏ qua lại cùng một nơi: chỉ một bản ghi, thời điểm được cập nhật', () async {
    unwrap(await repo.dismiss('n1', day10.subtract(const Duration(days: 40))));
    unwrap(await repo.dismiss('n1', day10));

    expect(box.length, 1);
    expect(
      unwrap(await repo.dismissedSince(day10.subtract(const Duration(days: 30)))),
      <String>{'n1'},
    );
  });

  test('nhiều nơi khác nhau lưu thành các bản ghi riêng', () async {
    unwrap(await repo.dismiss('a', day10));
    unwrap(await repo.dismiss('b', day10));
    expect(box.length, 2);
  });

  test('dữ liệu còn nguyên sau khi đóng và mở lại hộp', () async {
    unwrap(await repo.dismiss('n1', day10));
    await box.close();

    await openAll();
    expect(
      unwrap(await repo.dismissedSince(day10.subtract(const Duration(days: 1)))),
      <String>{'n1'},
    );
  });
}