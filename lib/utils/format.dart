// Small date/time formatting helpers shared by the wired screens.
// The UI prototype showed dates as '09 Dec 2026' and times as '08:15 AM'.
const _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// '09 Dec 2026'
String formatDay(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// '08:15 AM'
String formatTime(DateTime d) {
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final period = d.hour < 12 ? 'AM' : 'PM';
  return '$hour12:$minute $period';
}

/// '08:15 AM, 09 Dec 2026'
String formatDayTime(DateTime d) => '${formatTime(d)}, ${formatDay(d)}';

/// Parse a '09 Dec 2026' string back to a DateTime (midnight). Returns
/// null when the text does not match.
DateTime? parseDay(String text) {
  final parts = text.trim().split(' ');
  if (parts.length != 3) return null;
  final day = int.tryParse(parts[0]);
  final month = _months.indexOf(parts[1]) + 1;
  final year = int.tryParse(parts[2]);
  if (day == null || month == 0 || year == null) return null;
  return DateTime(year, month, day);
}

/// '02:34:18' from a Duration.
String formatElapsed(Duration d) {
  final hours = d.inHours.toString().padLeft(2, '0');
  final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
  final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}

/// '2h 34m' from a Duration.
String formatDurationShort(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  if (hours == 0) return '${minutes}m';
  return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
}
