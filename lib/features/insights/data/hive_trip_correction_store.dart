import 'dart:convert';

import 'package:hive/hive.dart';

import '../domain/trip_correction.dart';

class HiveTripCorrectionStore implements TripCorrectionStore {
  HiveTripCorrectionStore(this._box);

  static const String boxName = 'trip_corrections';

  final Box<String> _box;

  static String _key(String id) => 'corr:$id';

  @override
  List<TripCorrection> read(String journeyId) {
    final String? s = _box.get(_key(journeyId));
    if (s == null) return const <TripCorrection>[];
    try {
      return <TripCorrection>[
        for (final dynamic r in jsonDecode(s) as List<dynamic>)
          TripCorrection(r[0] as int, r[1] as int, r[2] as String),
      ];
    } on FormatException {
      return const <TripCorrection>[];
    } on TypeError {
      return const <TripCorrection>[];
    }
  }

  @override
  Future<void> save(String journeyId, TripCorrection correction) {
    final List<TripCorrection> all = <TripCorrection>[
      ...read(journeyId),
      correction,
    ];
    return _box.put(
      _key(journeyId),
      jsonEncode(<List<Object>>[
        for (final TripCorrection c in all) <Object>[c.startMs, c.endMs, c.mode],
      ]),
    );
  }
}