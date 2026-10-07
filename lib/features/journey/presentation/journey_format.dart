String formatDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(2).replaceAll('.', ',')} km';

String formatDuration(Duration d) {
  if (d.inHours >= 1) {
    final String mm = (d.inMinutes % 60).toString().padLeft(2, '0');
    return '${d.inHours} giờ $mm phút';
  }
  if (d.inMinutes >= 1) return '${d.inMinutes} phút';
  return '${d.inSeconds < 0 ? 0 : d.inSeconds} giây';
}

String _two(int v) => v.toString().padLeft(2, '0');

String formatDateTime(DateTime t) =>
    '${_two(t.day)}/${_two(t.month)}/${t.year} ${_two(t.hour)}:${_two(t.minute)}';

String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';