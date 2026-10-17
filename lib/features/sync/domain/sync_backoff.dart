import 'dart:math' as math;

Duration syncBackoff(int failures) {
  final int exponent = math.min(math.max(failures, 1), 10);
  final int seconds = math.min(math.pow(2, exponent).toInt(), 300);
  return Duration(seconds: seconds);
}