import '../../notes/domain/entities/note.dart';
import '../../places/domain/entities/note_signal.dart';
import 'place_history_store.dart';
import 'preference_model.dart';
import 'user_profile.dart';

/// Dựng hồ sơ sở thích hiện tại từ ghi chú và lịch sử trên máy. Không bao giờ ném lỗi: lịch sử đọc hỏng thì
/// dùng hồ sơ rỗng (xếp hạng trở về hành vi cũ).
class ProfileService {
  ProfileService({required PlaceHistoryStore store, DateTime Function()? clock})
      : _store = store,
        _clock = clock ?? DateTime.now;

  final PlaceHistoryStore _store;
  final DateTime Function() _clock;

  PreferenceModel build(Iterable<Note> notes) {
    try {
      return UserProfile.build(
        notes: notes.map(NoteSignal.fromNote),
        history: _store.all(),
        now: _clock().toUtc(),
      );
    } on Object {
      return UserProfile.empty;
    }
  }
}
