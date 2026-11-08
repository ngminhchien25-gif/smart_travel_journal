import 'package:hive/hive.dart';

import '../domain/trip_data_eraser.dart';

class HiveTripDataEraser implements TripDataEraser {
  HiveTripDataEraser({
    required Box<String> archive,
    required Box<String> corrections,
    required Box<String> narratives,
  }) : _archive = archive,
       _corrections = corrections,
       _narratives = narratives;

  static const String _rawPrefix = 'raw:';
  static const String _labelsPrefix = 'labels:';
  static const String _fixPrefix = 'fix:';
  static const String _corrPrefix = 'corr:';
  static const String _narrPrefix = 'narr:';

  final Box<String> _archive;
  final Box<String> _corrections;
  final Box<String> _narratives;

  @override
  Future<void> erase(String journeyId) async {
    await _archive.deleteAll(<String>[
      '$_rawPrefix$journeyId',
      '$_labelsPrefix$journeyId',
      '$_fixPrefix$journeyId',
    ]);
    await _corrections.delete('$_corrPrefix$journeyId');
    await _narratives.delete('$_narrPrefix$journeyId');
  }

  @override
  Future<int> eraseOrphans(Set<String> liveJourneyIds) async {
    final Set<String> orphans = <String>{};

    void scan(Box<String> box, List<String> prefixes) {
      for (final dynamic key in box.keys) {
        if (key is! String) continue;
        for (final String prefix in prefixes) {
          if (!key.startsWith(prefix)) continue;
          final String id = key.substring(prefix.length);
          if (!liveJourneyIds.contains(id)) orphans.add(id);
        }
      }
    }

    scan(_archive, <String>[_rawPrefix, _labelsPrefix, _fixPrefix]);
    scan(_corrections, <String>[_corrPrefix]);
    scan(_narratives, <String>[_narrPrefix]);

    for (final String id in orphans) {
      await erase(id);
    }
    return orphans.length;
  }
}
