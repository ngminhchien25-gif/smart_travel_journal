import 'package:smart_travel_journal/features/journey/data/services/tracking_prefs.dart';

class FakeTrackingPrefs implements TrackingPrefs {
  FakeTrackingPrefs({this.keep = true, this.shown = false, this.asked = false});

  bool keep;
  bool shown;
  bool asked;

  @override
  bool get keepScreenOn => keep;

  @override
  Future<void> setKeepScreenOn(bool value) async => keep = value;

  @override
  bool get askedBatteryOptimization => asked;

  @override
  Future<void> markAskedBatteryOptimization() async => asked = true;

  @override
  bool get shownGpsGuide => shown;

  @override
  Future<void> markShownGpsGuide() async => shown = true;
}
