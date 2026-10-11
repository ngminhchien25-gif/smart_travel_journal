import '../../journey/presentation/journey_format.dart';
import '../domain/entities/recommendation_reason.dart';
import '../domain/entities/time_slot.dart';

String slotLabel(TimeSlot slot) => switch (slot) {
      TimeSlot.morning => 'buổi sáng',
      TimeSlot.noon => 'buổi trưa',
      TimeSlot.afternoon => 'buổi chiều',
      TimeSlot.evening => 'buổi tối',
      TimeSlot.night => 'ban đêm',
    };

String reasonText(RecommendationReason r) => switch (r) {
      NearbyReason(:final double distanceM) => 'Cách ${formatDistance(distanceM)}',
      FavoriteCategoryReason(:final category) =>
        'Bạn hay ghi chú ${category.label.toLowerCase()}',
      GoodTimeReason(:final slot) => 'Hợp ${slotLabel(slot)}',
      HighlyRatedReason(:final double rating) =>
        'Đánh giá cao (${rating.toStringAsFixed(1).replaceAll('.', ',')})',
    };

String scorePercent(double score) => '${(score * 100).round()}%';

String radiusLabel(double meters) =>
    meters < 1000 ? '${meters.round()} m' : '${(meters / 1000).round()} km';

String weightText(double w) => w.toStringAsFixed(2).replaceAll('.', ',');