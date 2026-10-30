import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/trip_narrative.dart';

class HiveTripNarrativeStore implements TripNarrativeStore {
  HiveTripNarrativeStore(this._box);

  static const String boxName = 'trip_narratives';

  final Box<String> _box;

  static String _key(String id) => 'narr:$id';

  @override
  StoredNarrative? read(String journeyId) {
    final String? raw = _box.get(_key(journeyId));
    if (raw == null) return null;
    try {
      final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
      return StoredNarrative(
        m['fp'] as String,
        TripNarrative(
          title: m['title'] as String,
          summary: m['summary'] as String,
          source: NarrativeSource.ai,
        ),
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<void> save(String journeyId, StoredNarrative s) => _box.put(
    _key(journeyId),
    jsonEncode(<String, String>{
      'fp': s.fingerprint,
      'title': s.narrative.title,
      'summary': s.narrative.summary,
    }),
  );
}
