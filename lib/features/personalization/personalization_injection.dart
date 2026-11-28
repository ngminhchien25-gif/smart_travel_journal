import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../places/data/place_event_uploader.dart';
import '../places/data/place_search_service.dart';
import '../places/domain/entities/place.dart';
import '../places/domain/entities/place_event.dart';
import '../places/domain/place_event_logger.dart';
import 'data/hive_place_history_store.dart';
import 'data/hive_visit_day_store.dart';
import 'data/place_category_lookup.dart';
import 'domain/history_recorder.dart';
import 'domain/place_history_store.dart';
import 'domain/profile_service.dart';
import 'domain/visit_recorder.dart';
import '../journey/data/services/tracking_prefs.dart';

/// Gọi sau initPlaceEvents (sau initInsights thì cũng được: nơi gọi lượt ghé tra dịch vụ lúc chạy).
///
/// Cá nhân hóa chạy hoàn toàn trên máy: lịch sử nằm trong hộp Hive `place_history`, không gửi đi đâu.
/// Hàm này tự gắn vào bộ ghi sự kiện (nhận từng sự kiện) và vào nút xóa lịch sử (xóa luôn lịch sử trên máy),
/// nên không phải sửa tệp đăng ký của luồng ảnh.
Future<void> initPersonalization(GetIt sl) async {
  final Box<String> historyBox = await Hive.openBox<String>('place_history');
  final Box<String> visitBox = await Hive.openBox<String>('place_visit_days');
  try {
    // mở sẵn hộp cài đặt ghi hành trình để màn hình cài đặt đọc được (giao diện không tự mở hộp)
    await HiveTrackingPrefs.open();
  } on Object {
    // bỏ qua
  }

  final HivePlaceHistoryStore history = HivePlaceHistoryStore(historyBox);
  try {
    await history.purgeCorrupt();
  } on Object {
    // bỏ qua
  }
  final HiveVisitDayStore visitDays = HiveVisitDayStore(visitBox);

  final PlaceCategoryLookup lookup = PlaceCategoryLookup(
    places: () => sl.isRegistered<PlaceSearchService>()
        ? sl<PlaceSearchService>().allPlaces
        : const <Place>[],
  );
  final PlaceHistoryRecorder recorder = PlaceHistoryRecorder(store: history, categoryOf: lookup.call);

  sl
    ..registerSingleton<PlaceHistoryStore>(history)
    ..registerLazySingleton<ProfileService>(() => ProfileService(store: history))
    ..registerLazySingleton<VisitRecorder>(
      () => VisitRecorder(
        days: visitDays,
        log: (String placeId, DateTime at) async {
          if (!sl.isRegistered<PlaceEventLogger>()) return;
          await sl<PlaceEventLogger>().log(placeId, PlaceEventType.visit, at: at);
        },
      ),
    );

  if (sl.isRegistered<PlaceEventLogger>()) {
    final PlaceEventLogger logger = sl<PlaceEventLogger>();
    final void Function(PlaceEvent)? previous = logger.onLogged;
    logger.onLogged = (PlaceEvent e) {
      previous?.call(e);
      recorder.onEvent(e);
    };
  }

  if (sl.isRegistered<PlaceEventUploader>()) {
    final PlaceEventUploader uploader = sl<PlaceEventUploader>();
    final Future<void> Function()? previous = uploader.onCleared;
    uploader.onCleared = () async {
      await previous?.call();
      await history.clear();
      await visitDays.clear(DateTime.now());
    };
  }
}
