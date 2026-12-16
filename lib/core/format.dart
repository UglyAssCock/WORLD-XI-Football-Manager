/// Display formatting helpers.
String money(num v, {bool short = true}) {
  final neg = v < 0;
  final a = v.abs().toDouble();
  String s;
  if (a >= 1e9) {
    s = '€${(a / 1e9).toStringAsFixed(2)}B';
  } else if (a >= 1e6) {
    s = '€${(a / 1e6).toStringAsFixed(a >= 1e8 ? 0 : 1)}M';
  } else if (a >= 1e3) {
    s = '€${(a / 1e3).toStringAsFixed(a >= 1e5 ? 0 : 1)}K';
  } else {
    s = '€${a.toStringAsFixed(0)}';
  }
  return neg ? '-$s' : s;
}

String wageStr(num perWeek) => '${money(perWeek)}/wk';

String pct(double v) => '${(v * 100).toStringAsFixed(0)}%';

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  switch (n % 10) {
    case 1:
      return '${n}st';
    case 2:
      return '${n}nd';
    case 3:
      return '${n}rd';
    default:
      return '${n}th';
  }
}

double clampD(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);
int clampI(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);
