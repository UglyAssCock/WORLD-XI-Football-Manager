/// Game calendar helpers. A game day is an integer count of days since
/// 1 January 2000 (UTC). Using integers keeps scheduling cheap and saves small.
class GameDate {
  static final DateTime epoch = DateTime.utc(2000, 1, 1);

  static int fromYmd(int y, int m, int d) =>
      DateTime.utc(y, m, d).difference(epoch).inDays;

  static DateTime toDate(int day) => epoch.add(Duration(days: day));

  static int year(int day) => toDate(day).year;
  static int month(int day) => toDate(day).month;
  static int dayOfMonth(int day) => toDate(day).day;

  /// 1 = Monday ... 7 = Sunday.
  static int weekday(int day) => toDate(day).weekday;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static String monthName(int m) => _months[(m - 1) % 12];

  static String format(int day) {
    final d = toDate(day);
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  static String formatLong(int day) {
    final d = toDate(day);
    return '${_wd[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  static String short(int day) {
    final d = toDate(day);
    return '${d.day} ${_months[d.month - 1]}';
  }

  /// First day >= [day] that falls on [weekday].
  static int nextWeekday(int day, int weekday) {
    var d = day;
    while (GameDate.weekday(d) != weekday) {
      d++;
    }
    return d;
  }

  static int addMonths(int day, int months) {
    final d = toDate(day);
    var m = d.month - 1 + months;
    final y = d.year + (m / 12).floor();
    m = m % 12;
    final dim = DateTime.utc(y, m + 2, 0).day;
    return fromYmd(y, m + 1, d.day > dim ? dim : d.day);
  }

  static int ageOn(int birthDay, int today) {
    final b = toDate(birthDay);
    final t = toDate(today);
    var age = t.year - b.year;
    if (t.month < b.month || (t.month == b.month && t.day < b.day)) age--;
    return age;
  }

  static String seasonLabel(int startYear, bool calendarYear) =>
      calendarYear
          ? '$startYear'
          : '$startYear/${((startYear + 1) % 100).toString().padLeft(2, '0')}';
}
