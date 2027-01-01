import 'app.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String clockTime(DateTime t) => '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';

String day(DateTime t) {
  final n = clock().toLocal();
  final d = DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  if (d == 0) return 'Today';
  if (d == 1) return 'Tomorrow';
  if (d == -1) return 'Yesterday';
  return '${_days[t.weekday - 1]}, ${t.day} ${_months[t.month - 1]}${t.year == n.year ? '' : ' ${t.year}'}';
}

String starts(DateTime? t) => t == null ? 'Time to be confirmed' : '${day(t)}, ${clockTime(t)}';

String ago(DateTime? t) {
  if (t == null) return '';
  final d = clock().difference(t);
  if (d.inSeconds < 90) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return d.inHours == 1 ? '1 hour ago' : '${d.inHours} hours ago';
  return day(t);
}

String longDate(String ymd) {
  final t = DateTime.tryParse(ymd);
  return t == null ? '' : '${t.day} ${_months[t.month - 1]} ${t.year}';
}

String count(int n, String one, [String? more]) => '$n ${n == 1 ? one : more ?? '${one}s'}';

/// "2h 05m" until a match starts, up to two days before. Empty: too far away, or it has started.
String until(DateTime? t) {
  if (t == null) return '';
  final m = t.difference(clock()).inMinutes;
  if (!t.isAfter(clock()) || m >= 2880) return '';
  return m < 1 ? 'a moment' : m >= 1440 ? '1 day${m >= 1500 ? ' ${(m - 1440) ~/ 60}h' : ''}' : m < 60 ? '$m min' : '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
}

DateTime clockNow() => clock().toLocal();
