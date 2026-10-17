import 'package:flutter_test/flutter_test.dart';

import 'package:smart_travel_journal/features/sync/presentation/cubit/sync_state.dart';
import 'package:smart_travel_journal/features/sync/presentation/sync_status_label.dart';

final DateTime synced = DateTime(2026, 10, 14, 8, 5);

void main() {
  test('chưa đồng bộ lần nào', () {
    expect(syncStatusLabel(const SyncState()), 'Chưa đồng bộ');
  });

  test('đã đồng bộ: kèm giờ', () {
    expect(syncStatusLabel(SyncState(status: SyncStatus.success, lastSyncedAt: synced)),
        'Đã đồng bộ 08:05');
  });

  test('còn thay đổi chờ gửi: nêu số lượng, ưu tiên hơn "đã đồng bộ"', () {
    expect(
      syncStatusLabel(SyncState(status: SyncStatus.success, pendingCount: 3, lastSyncedAt: synced)),
      '3 chờ đồng bộ',
    );
  });

  test('đang đồng bộ: ưu tiên cao nhất', () {
    expect(
      syncStatusLabel(const SyncState(status: SyncStatus.syncing, pendingCount: 3)),
      'Đang đồng bộ...',
    );
  });

  test('lỗi: kèm số chờ nếu có', () {
    expect(syncStatusLabel(const SyncState(status: SyncStatus.failure)), 'Lỗi đồng bộ');
    expect(
      syncStatusLabel(const SyncState(status: SyncStatus.failure, pendingCount: 2)),
      'Lỗi đồng bộ · 2 chờ',
    );
  });
}