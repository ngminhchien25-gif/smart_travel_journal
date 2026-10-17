import '../../journey/presentation/journey_format.dart';
import 'cubit/sync_state.dart';

String syncStatusLabel(SyncState s) {
  if (s.status == SyncStatus.syncing) return 'Đang đồng bộ...';
  if (s.status == SyncStatus.failure) {
    return s.pendingCount > 0
        ? 'Lỗi đồng bộ · ${s.pendingCount} chờ'
        : 'Lỗi đồng bộ';
  }
  if (s.pendingCount > 0) return '${s.pendingCount} chờ đồng bộ';
  final DateTime? at = s.lastSyncedAt;
  return at == null ? 'Chưa đồng bộ' : 'Đã đồng bộ ${formatTime(at.toLocal())}';
}