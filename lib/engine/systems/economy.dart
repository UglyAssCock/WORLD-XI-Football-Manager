import 'dart:math' as math;

import '../../core/dates.dart';
import '../../models/people.dart';
import '../../models/world.dart';

/// Monetary models: market values, wages and club revenue levels.
class Economy {
  /// Annual revenue baseline for a club reputation (EUR).
  static double revenueFor(double rep) => 110000 * math.pow(1.088, rep).toDouble();

  /// Market value of a player in EUR.
  static int value(Player p, int today, {double leagueRep = 50}) {
    final age = GameDate.ageOn(p.birthDay, today);
    var v = 320.0 * math.pow(1.077, p.ca);
    if (age <= 23 && p.pa > p.ca) {
      final youth = (24 - age) / 6;
      v *= 1 + (p.pa - p.ca) / 35 * youth;
    }
    if (age >= 29) v *= math.pow(0.8, (age - 28));
    final c = p.contract;
    if (c != null) {
      final yearsLeft = (c.expiry - today) / 365;
      if (yearsLeft < 0.5) {
        v *= 0.45;
      } else if (yearsLeft < 1.2) {
        v *= 0.7;
      } else if (yearsLeft > 3) {
        v *= 1.1;
      }
    } else {
      v *= 0.3;
    }
    v *= 0.55 + leagueRep / 100 * 0.9;
    if (p.injury != null && p.injury!.severity >= 2) v *= 0.8;
    // Round to sensible market figures.
    if (v > 1e6) return ((v / 1e5).round() * 1e5).toInt();
    if (v > 1e4) return ((v / 1e3).round() * 1e3).toInt();
    return math.max(0, v.round());
  }

  /// Weekly wage a player would expect at a club of [clubRep].
  static int expectedWage(Player p, double clubRep, int today) {
    final age = GameDate.ageOn(p.birthDay, today);
    final abilityWage = 6 * math.pow(1.06, p.ca);
    final clubFactor = 0.25 + math.pow(clubRep / 100, 1.6) * 2.2;
    var w = abilityWage * clubFactor;
    if (age < 20) w *= 0.6;
    if (p.reputation > 70) w *= 1 + (p.reputation - 70) / 60;
    return math.max(50, ((w / 10).round() * 10)).toInt();
  }

  /// Sustainable weekly wage bill for a club.
  static int wageBill(Club c) => (revenueFor(c.reputation) * 0.6 / 52).round();

  static int ticketPriceFor(double rep) => (6 + rep * 0.75).round();

  static int capacityFor(double rep, double tierFactor) {
    final base = 1500 + math.pow(rep, 2.15) * 2.4 * tierFactor;
    return (base / 100).round() * 100;
  }
}
