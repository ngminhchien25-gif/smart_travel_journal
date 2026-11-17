import 'package:hive/hive.dart';

import '../domain/place_event_logger.dart';

class HivePlaceEventSettings implements PlaceEventSettings {
  HivePlaceEventSettings(this._box);

  final Box<String> _box;

  static const String _uploadSearchTextKey = 'upload_search_text';

  /// Mặc định bật: chỉ tắt khi người dùng chủ động tắt.
  @override
  bool get uploadSearchText => _box.get(_uploadSearchTextKey) != '0';

  @override
  Future<void> setUploadSearchText(bool value) =>
      _box.put(_uploadSearchTextKey, value ? '1' : '0');
}
