import 'dart:math' as math;

import '../../models/attributes.dart';
import '../../models/misc.dart';
import '../../models/people.dart';

import '../world/game_state.dart';

/// Injuries, recovery, fitness and the medical department.
class Medical {
  final GameState g;
  Medical(this.g);

  // name, min days, max days, severity
  static const table = <List<Object>>[
    ['Bruised foot', 3, 8, 0],
    ['Dead leg', 2, 6, 0],
    ['Twisted ankle', 5, 14, 0],
    ['Tight hamstring', 4, 10, 0],
    ['Minor knock', 1, 4, 0],
    ['Calf strain', 10, 25, 1],
    ['Groin strain', 12, 28, 1],
    ['Hamstring strain', 14, 35, 1],
    ['Sprained ankle', 12, 30, 1],
    ['Thigh strain', 10, 24, 1],
    ['Back spasms', 6, 18, 1],
    ['Concussion', 7, 16, 1],
    ['Broken toe', 20, 40, 1],
    ['Knee ligament damage', 45, 90, 2],
    ['Torn hamstring', 40, 80, 2],
    ['Broken arm', 35, 60, 2],
    ['Fractured ankle', 70, 120, 2],
    ['Cruciate ligament rupture', 180, 290, 2],
    ['Achilles tendon rupture', 160, 260, 2],
    ['Metatarsal fracture', 50, 95, 2],
  ];

  int _medicalLevel(Player p) {
    final c = p.clubId >= 0 ? g.clubs[p.clubId] : null;
    if (c == null) return 8;
    var staffQ = 0.0;
    var n = 0;
    for (final id in c.staffIds) {
      final s = g.staff[id];
      if (s != null && (s.role == StaffRole.physio || s.role == StaffRole.doctor || s.role == StaffRole.sportsScientist)) {
        staffQ += s.quality;
        n++;
      }
    }
    final q = n == 0 ? 6.0 : staffQ / n;
    return ((c.medical + q) / 2).round();
  }

  void injure(Player p, {bool matchInjury = false, int? forceSeverity}) {
    final r = g.rngFor(p.id, 31);
    final prone = p.attrs[A.injuryProneness];
    // Severity distribution, worse for injury-prone players with recent injuries.
    var sevRoll = r.nextDouble() + prone * 0.008 + math.min(0.15, p.injuryLoad / 600);
    int sev = forceSeverity ?? (sevRoll < 0.62 ? 0 : (sevRoll < 0.93 ? 1 : 2));
    final options = table.where((t) => t[3] == sev).toList();
    final t = options[r.nextInt(options.length)];
    final lo = t[1] as int, hi = t[2] as int;
    var days = r.range(lo, hi);
    final med = _medicalLevel(p);
    days = (days * (1.12 - med * 0.012)).round().clamp(1, 400);
    p.injury = Injury(t[0] as String, days, days, sev);
    if (g.isUserTeam(p.clubId, false)) {
      g.addMessage(MsgCat.injury, '${p.name} injured',
          '${p.name} has suffered a ${(t[0] as String).toLowerCase()} and is expected to be out for ${_duration(days)}.',
          priority: sev >= 2 ? 1 : 0, ref: p.id);
    }
    if (sev >= 2 && p.reputation >= 60) {
      g.addNews(NewsCat.injury, '${p.name} faces long lay-off',
          '${p.name} (${g.clubs[p.clubId]?.name ?? 'free agent'}) will miss around ${_duration(days)} with a ${(t[0] as String).toLowerCase()}.',
          clubs: p.clubId >= 0 ? [p.clubId] : null);
    }
  }

  static String _duration(int days) {
    if (days < 10) return '$days days';
    if (days < 60) return '${(days / 7).round()} weeks';
    return '${(days / 30).round()} months';
  }

  /// Daily recovery for one player.
  void tick(Player p, int trainingLoad) {
    final inj = p.injury;
    if (inj != null) {
      inj.daysLeft--;
      if (inj.daysLeft <= 0) {
        p.injury = null;
        p.injuryLoad += inj.totalDays;
        p.condition = math.min(p.condition, 72);
        p.sharpness = math.min(p.sharpness, 45);
        if (g.isUserTeam(p.clubId, false)) {
          g.addMessage(MsgCat.injury, '${p.name} back in training',
              '${p.name} has recovered from injury (${inj.name}).', ref: p.id);
        }
      }
      return;
    }
    final nf = p.attrs[A.naturalFitness];
    p.condition = math.min(100, p.condition + 2.4 + nf * 0.22 - trainingLoad * 0.6);
    if (p.lastMatchDay < g.day - 8) p.sharpness = math.max(35, p.sharpness - 0.35);
    // Training injuries: rare, more likely when tired or injury-prone.
    if (p.clubId >= 0 && p.squad <= 1) {
      final risk = 0.00022 * (0.6 + p.attrs[A.injuryProneness] / 10) * (1 + trainingLoad * 0.4) *
          (p.condition < 70 ? 1.8 : 1.0);
      if (g.rngFor(p.id, 3).chance(risk)) injure(p);
    }
  }

  /// Daily processing of every player.
  void daily() {
    final userClub = g.manager.clubId;
    final intensity = g.training.intensity;
    for (final p in g.players.values) {
      tick(p, p.clubId == userClub && userClub >= 0 ? intensity : 1);
    }
  }
}
