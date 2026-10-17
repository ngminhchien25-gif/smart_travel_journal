import 'package:equatable/equatable.dart';

enum SyncStatus { idle, syncing, success, failure }

class SyncState extends Equatable {
  const SyncState({
    this.status = SyncStatus.idle,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.errorMessage,
    this.dataRevision = 0,
  });

  final SyncStatus status;

  final int pendingCount;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  final int dataRevision;

  SyncState copyWith({
    SyncStatus? status,
    int? pendingCount,
    DateTime? lastSyncedAt,
    String? errorMessage,
    int? dataRevision,
    bool clearError = false,
  }) {
    return SyncState(
      status: status ?? this.status,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      dataRevision: dataRevision ?? this.dataRevision,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[status, pendingCount, lastSyncedAt, errorMessage, dataRevision];
}