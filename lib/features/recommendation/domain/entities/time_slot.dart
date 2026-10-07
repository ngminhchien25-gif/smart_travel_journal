enum TimeSlot {
  morning, 
  noon, 
  afternoon, 
  evening, 
  night;

  static TimeSlot fromHour(int hour) {
    assert(hour >= 0 && hour <= 23);
    if (hour >= 5 && hour < 10) return TimeSlot.morning;
    if (hour >= 10 && hour < 14) return TimeSlot.noon;
    if (hour >= 14 && hour < 18) return TimeSlot.afternoon;
    if (hour >= 18 && hour < 22) return TimeSlot.evening;
    return TimeSlot.night;
  }
}