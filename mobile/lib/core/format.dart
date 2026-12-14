// Money, dates and validation helpers. Same rules and wording as the web app (src/backend/money.ts,
// src/app/hooks.ts), so tests can assert identical strings on web and mobile. Amounts are integer cents.

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsLong = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _group(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// 245000 -> "$2,450.00"; negatives get a true minus sign: "−$2,450.00".
String usd(num cents) {
  final c = cents.round();
  final neg = c < 0;
  final a = c.abs();
  return '${neg ? '−' : ''}\$${_group(a ~/ 100)}.${(a % 100).toString().padLeft(2, '0')}';
}

/// 1234567 -> "1,234,567"
String grouped(int n) => n < 0 ? '-${_group(-n)}' : _group(n);

/// "12,345.67" without a currency sign (statements).
String plainAmount(int cents) => '${_group(cents.abs() ~/ 100)}.${(cents.abs() % 100).toString().padLeft(2, '0')}';

final _amountRule = RegExp(r'^(\d{1,3}(,\d{3})+|\d+)(\.\d{1,2})?$');

/// "$1,245.5" -> 124550. Returns null when the text isn't a valid amount with up to 2 decimals.
int? parseAmount(String text) {
  final clean = text.trim().replaceFirst(RegExp(r'^\$'), '');
  if (!_amountRule.hasMatch(clean)) return null;
  final noCommas = clean.replaceAll(',', '');
  if (noCommas.split('.')[0].length > 10) return null;
  final v = double.tryParse(noCommas);
  if (v == null) return null;
  return (v * 100).round();
}

/// What JavaScript's Number(text) would give, as String(n) prints it; null when it isn't a finite number > 0.
/// Used where the web app accepts a pasted number as-is (Send money amount).
String? jsNumberString(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  num? n;
  final hex = RegExp(r'^0[xX][0-9a-fA-F]+$');
  if (hex.hasMatch(t)) {
    n = int.tryParse(t.substring(2), radix: 16);
  } else if (RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$').hasMatch(t)) {
    n = double.tryParse(t);
  }
  if (n == null || !n.isFinite || n <= 0) return null;
  if (n == n.roundToDouble() && n.abs() < 1e21) return n.round().toString();
  var s = n.toString();
  if (s.contains('e') || s.contains('E')) return null;
  return s;
}

/// "••4217"
String maskAccount(String number) => '••${number.length >= 4 ? number.substring(number.length - 4) : number}';

/// "(•••) •••-4567"
String maskPhone(String phone) => '(•••) •••-${phone.length >= 4 ? phone.substring(phone.length - 4) : phone}';

/// "a••••@example.com"
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at < 1) return email;
  return '${email[0]}••••${email.substring(at)}';
}

/// "(415) 555-0142"
String formatPhone(String phone) {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  return d.length == 10 ? '(${d.substring(0, 3)}) ${d.substring(3, 6)}-${d.substring(6)}' : phone;
}

/// ABA routing number checksum.
bool validRouting(String r) {
  if (!RegExp(r'^\d{9}$').hasMatch(r) || RegExp(r'^0+$').hasMatch(r)) return false;
  final d = r.split('').map(int.parse).toList();
  return (3 * (d[0] + d[3] + d[6]) + 7 * (d[1] + d[4] + d[7]) + (d[2] + d[5] + d[8])) % 10 == 0;
}

/// US Social Security number: 9 digits, area not 000, 666 or 9xx; group and serial not all zeros.
bool validSsn(String ssn) {
  final d = ssn.replaceAll(RegExp(r'\D'), '');
  if (!RegExp(r'^\d{9}$').hasMatch(d)) return false;
  final area = d.substring(0, 3), group = d.substring(3, 5), serial = d.substring(5);
  return area != '000' && area != '666' && area[0] != '9' && group != '00' && serial != '0000';
}

final phoneRule = RegExp(r'^[2-9]\d{2}[2-9]\d{6}$');
final emailRule = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
final passwordRule = RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$');
final nameRule = RegExp(r"^[A-Za-z][A-Za-z .'-]{1,59}$");
const weakPasswordMessage = 'Use at least 8 characters with an uppercase letter, a lowercase letter, a number and a symbol.';

/// 0 empty, 1 Weak, 2 Fair, 3 Good, 4 Strong (same scoring as the web).
int passwordStrength(String v) {
  if (v.isEmpty) return 0;
  var s = 0;
  if (v.length >= 8) s++;
  if (RegExp(r'[A-Z]').hasMatch(v) && RegExp(r'[a-z]').hasMatch(v)) s++;
  if (RegExp(r'\d').hasMatch(v)) s++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(v) && v.length >= 10) s++;
  return s < 1 ? 1 : s;
}

DateTime local(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

String _hm(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "Dec 1, 2026"
String fmtDate(int ms) {
  final d = local(ms);
  return '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

/// "Dec 1, 2026, 10:00 AM"
String fmtDateTime(int ms) => '${fmtDate(ms)}, ${_hm(local(ms))}';

/// "10:00 AM"
String fmtTime(int ms) => _hm(local(ms));

/// "Dec 1, 10:00 AM" (no year)
String fmtShortDateTime(int ms) {
  final d = local(ms);
  return '${_months[d.month - 1]} ${d.day}, ${_hm(d)}';
}

/// "Today, 9:41 AM", "Yesterday, 9:41 AM", "Nov 28, 9:41 AM"
String relDay(int ms) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
  if (ms >= start) return 'Today, ${fmtTime(ms)}';
  if (ms >= start - 86400000) return 'Yesterday, ${fmtTime(ms)}';
  final d = local(ms);
  return '${_months[d.month - 1]} ${d.day}, ${fmtTime(ms)}';
}

/// Day heading for grouped lists: "Today", "Yesterday", "Mon, Nov 30".
String dayLabel(int ms) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
  if (ms >= start) return 'Today';
  if (ms >= start - 86400000) return 'Yesterday';
  final d = local(ms);
  return '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
}

/// "2026-12-01" -> "Dec 1, 2026"
String isoToUs(String iso) {
  final p = iso.split('-');
  if (p.length != 3) return iso;
  final m = int.tryParse(p[1]) ?? 1;
  return '${_months[m - 1]} ${int.tryParse(p[2]) ?? p[2]}, ${p[0]}';
}

/// "2026-12-01" -> "Dec 1"
String isoToShort(String iso) {
  final p = iso.split('-');
  if (p.length != 3) return iso;
  final m = int.tryParse(p[1]) ?? 1;
  return '${_months[m - 1]} ${int.tryParse(p[2]) ?? p[2]}';
}

/// "2026-11" -> "November 2026"
String monthLabel(String ym) {
  final p = ym.split('-');
  if (p.length != 2) return ym;
  final m = int.tryParse(p[1]) ?? 1;
  return '${_monthsLong[m - 1]} ${p[0]}';
}

/// Local calendar date as YYYY-MM-DD, offset by [days].
String localIso([int days = 0]) {
  final d = DateTime.now().add(Duration(days: days));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String isoOf(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "MM/DD/YYYY" as on printed statements.
String numericDate(int ms) {
  final d = local(ms);
  return '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}/${d.year}';
}

/// "2026-12-01 10:00" (CSV exports)
String csvTimestamp(int ms) {
  final d = local(ms);
  String p(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}';
}

const _ones = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
const _tens = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];

String _under1000(int n) {
  final h = n ~/ 100, r = n % 100;
  final rest = r < 20 ? _ones[r] : _tens[r ~/ 10] + (r % 10 > 0 ? '-${_ones[r % 10]}' : '');
  return [if (h > 0) '${_ones[h]} hundred', if (rest.isNotEmpty) rest].join(' ');
}

/// 25000 cents -> "Two hundred fifty and 00/100 dollars", as written on a check.
String amountInWords(int cents) {
  if (cents <= 0) return 'Zero and 00/100 dollars';
  var n = cents ~/ 100;
  final c = cents % 100;
  final parts = <String>[];
  for (final u in const [[1000000000, 'billion'], [1000000, 'million'], [1000, 'thousand'], [1, '']]) {
    final v = u[0] as int;
    final q = n ~/ v;
    if (q > 0) {
      final name = u[1] as String;
      parts.add(_under1000(q) + (name.isNotEmpty ? ' $name' : ''));
      n -= q * v;
    }
  }
  final words = parts.isEmpty ? 'zero' : parts.join(' ');
  return '${words[0].toUpperCase()}${words.substring(1)} and ${c.toString().padLeft(2, '0')}/100 dollars';
}

String initials(String name) =>
    name.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase();

String firstName(String name) => name.split(' ').first;

String capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
