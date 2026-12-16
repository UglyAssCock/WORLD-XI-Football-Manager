import 'dart:math' as math;

/// Deterministic, seedable pseudo-random generator (SplitMix64 core).
///
/// Every stochastic system in the game draws from an [Rng] that is derived
/// from the world seed, so a saved state always reproduces the same outcome.
class Rng {
  int _state;
  Rng(int seed) : _state = seed ^ 0x5DEECE66D;

  /// Derive an independent stream from a seed and any number of keys.
  factory Rng.derive(int seed, [int a = 0, int b = 0, int c = 0]) {
    var h = seed * 0x9E3779B97F4A7C15 + a;
    h = _mix(h) + b * 0xBF58476D1CE4E5B9;
    h = _mix(h) + c * 0x94D049BB133111EB;
    return Rng(_mix(h));
  }

  int get state => _state;
  set state(int s) => _state = s;

  static int _mix(int z) {
    z = (z ^ (z >>> 30)) * 0xBF58476D1CE4E5B9;
    z = (z ^ (z >>> 27)) * 0x94D049BB133111EB;
    return z ^ (z >>> 31);
  }

  int _next() {
    _state = _state + 0x9E3779B97F4A7C15;
    return _mix(_state);
  }

  /// Uniform double in [0, 1).
  double nextDouble() => (_next() >>> 11) / 9007199254740992.0;

  /// Uniform int in [0, n).
  int nextInt(int n) {
    if (n <= 1) return 0;
    return ((_next() >>> 1) % n);
  }

  /// Uniform int in [lo, hi] inclusive.
  int range(int lo, int hi) => hi <= lo ? lo : lo + nextInt(hi - lo + 1);

  double rangeD(double lo, double hi) => lo + (hi - lo) * nextDouble();

  bool chance(double p) => nextDouble() < p;

  /// Standard normal sample (Box-Muller).
  double gaussian([double mean = 0, double sd = 1]) {
    var u = nextDouble();
    if (u < 1e-12) u = 1e-12;
    final v = nextDouble();
    return mean + sd * math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
  }

  T pick<T>(List<T> list) => list[nextInt(list.length)];

  /// Picks an index according to non-negative weights.
  int weighted(List<double> weights) {
    var total = 0.0;
    for (final w in weights) {
      total += w > 0 ? w : 0;
    }
    if (total <= 0) return nextInt(weights.length);
    var r = nextDouble() * total;
    for (var i = 0; i < weights.length; i++) {
      final w = weights[i] > 0 ? weights[i] : 0;
      if (r < w) return i;
      r -= w;
    }
    return weights.length - 1;
  }

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }

  /// Poisson sample with mean [lambda].
  int poisson(double lambda) {
    if (lambda <= 0) return 0;
    final l = math.exp(-lambda);
    var k = 0;
    var p = 1.0;
    do {
      k++;
      p *= nextDouble();
    } while (p > l && k < 30);
    return k - 1;
  }
}
