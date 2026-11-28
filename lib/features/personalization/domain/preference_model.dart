import '../../notes/domain/entities/note_category.dart';

/// Hồ sơ sở thích của người dùng, tính hoàn toàn trên máy. Các nơi khác chỉ phụ thuộc giao diện này,
/// không phụ thuộc cách lưu.
abstract interface class PreferenceModel {
  /// 0..1: mức ưa thích nhóm [c]. Hồ sơ rỗng thì trung tính (0,5), như khi chưa có cá nhân hóa.
  double categoryPreference(NoteCategory c);

  /// 0..1: mức gần gũi với một địa điểm cụ thể (từ lịch sử). 0 nếu chưa từng tương tác.
  double placeAffinity(String placeId);

  /// 0..1: nhóm [c] hợp với khung giờ [slot] (`morning|noon|afternoon|evening|night`) đến đâu.
  double slotAffinity(NoteCategory c, String slot);

  /// Chưa có dữ liệu nào (không ghi chú, không lịch sử).
  bool get isEmpty;
}

/// Tùy chọn: hồ sơ có đếm số lượt ghé từng địa điểm (dùng để hiện lý do "Bạn đã ghé nhiều lần").
abstract interface class VisitCounts {
  int visitCount(String placeId);
}

/// Tùy chọn: mức ưa thích chỉ của những nhóm thật sự có dữ liệu (dùng để gửi cho gợi ý AI,
/// chỉ gửi mức theo nhóm, không gửi tên địa điểm).
abstract interface class CategoryProfile {
  Map<NoteCategory, double> get categoryLevels;
}
