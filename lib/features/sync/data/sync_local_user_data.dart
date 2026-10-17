import '../../auth/domain/local_user_data.dart';
import '../../notes/data/datasources/note_local_data_source.dart';
import '../domain/sync_ports.dart';
import 'repositories/sync_local_impl.dart';

class SyncLocalUserData implements LocalUserData {
  SyncLocalUserData(this._notes, this._meta) : _local = SyncLocalImpl(_notes);

  final NoteLocalDataSource _notes;
  final SyncMeta _meta;
  final SyncLocalImpl _local;

  @override
  Future<int> unsyncedCount() async => _local.pending().length;

  @override
  Future<void> wipe() async {
    await _notes.clearAll();
    await _meta.clear();
  }
}