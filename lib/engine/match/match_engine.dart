import 'dart:math' as math;

import '../../core/rng.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import 'team_sheet.dart';

/// Conditions surrounding a match.
class MatchContext {
  int seed;
  String homeName, awayName;
  int weather; // 0 clear, 1 rain, 2 heavy rain, 3 snow, 4 heat, 5 wind
  double pitch; // 0-100
  double refStrictness; // 0.7-1.3
  bool varOn;
  double importance; // 0-1
  bool neutral;
  bool knockout; // extra time & penalties if level
  bool derby;
  double homeMorale, awayMorale; // 0-100 team averages
  double homeCohesion, awayCohesion; // 0-100
  double crowd; // 0-1 atmosphere strength
  int aggHome = 0, aggAway = 0; // previous leg aggregate (home team of THIS match)
  bool secondLeg = false;
  bool homeAi = true, awayAi = true;
  double homeTalent = 1.0, awayTalent = 1.0; // AI difficulty multipliers
  MatchContext({required this.seed, required this.homeName, required this.awayName,
      this.weather = 0, this.pitch = 80, this.refStrictness = 1, this.varOn = false,
      this.importance = 0.5, this.neutral = false, this.knockout = false,
      this.derby = false, this.homeMorale = 65, this.awayMorale = 65,
      this.homeCohesion = 60, this.awayCohesion = 60, this.crowd = 0.6});

  static const weatherNames = ['Clear', 'Rain', 'Heavy rain', 'Snow', 'Hot', 'Windy'];
}

class MatchEvent {
  final int minute;
  final String type;
  final int side; // 0 home, 1 away, -1 neutral
  final int playerId;
  final int otherId;
  final String text;
  MatchEvent(this.minute, this.type, this.side, this.text, {this.playerId = -1, this.otherId = -1});
  List toJson() => [minute, type, side, text];
}

/// Ball position frame used by the 2D visualiser.
class Frame {
  final int minute;
  final int side; // possession
  final double x, y; // 0-100 along/ across pitch (home goal at x=0)
  final String event;
  Frame(this.minute, this.side, this.x, this.y, this.event);
}

class MP {
  final Player p;
  int slot;
  Pos pos;
  Role role;
  int duty;
  int instr;
  double cond;
  double form;
  double rating = 6.0;
  int goals = 0, assists = 0, shots = 0, onTarget = 0, passes = 0, passOk = 0,
      keyPasses = 0, tackles = 0, interceptions = 0, saves = 0, fouls = 0,
      yellow = 0, minOn = 0, minOff = -1;
  double xg = 0, xa = 0;
  bool red = false, injured = false, active = true;
  MP(this.p, this.slot, this.pos, this.role, this.duty, this.instr, this.cond, this.form);

  double eff(int a) {
    final base = p.attrs[a].toDouble();
    double c;
    if (a >= A.acceleration && a <= A.naturalFitness) {
      c = 0.62 + 0.38 * cond / 100;
    } else {
      c = 0.86 + 0.14 * cond / 100;
    }
    var v = base * c * form;
    if (injured) v *= 0.6;
    return v;
  }

  int minutesPlayed(int end) => (minOff < 0 ? end : minOff) - minOn;
}

class Side {
  final int idx;
  final List<MP> onPitch = [];
  final List<MP> all = [];
  final List<Player> bench;
  Tactic tactic;
  int subsUsed = 0;
  int goals = 0;
  int poss = 0, shots = 0, onT = 0, blocked = 0, bigCh = 0, passes = 0,
      passOk = 0, keyPasses = 0, crosses = 0, crossOk = 0, tackles = 0,
      interceptions = 0, fouls = 0, corners = 0, offsides = 0, saves = 0,
      yellows = 0, reds = 0;
  double xg = 0;
  double teamMod = 0;
  Side(this.idx, this.bench, this.tactic);

  MP? get keeper {
    for (final m in onPitch) {
      if (m.pos == Pos.gk) return m;
    }
    return onPitch.isEmpty ? null : onPitch.first;
  }

  List<int> statLine(Side other) {
    final tot = poss + other.poss;
    return [
      tot == 0 ? 50 : (poss * 100 / tot).round(), shots, onT, blocked,
      (xg * 100).round(), bigCh, passes,
      passes == 0 ? 0 : (passOk * 100 / passes).round(), keyPasses, crosses,
      crosses == 0 ? 0 : (crossOk * 100 / crosses).round(), tackles,
      interceptions, fouls, corners, offsides, saves, yellows, reds
    ];
  }
}

class PlayerLine {
  final int playerId, side, minutes, goals, assists, shots, onTarget, passes,
      passOk, keyPasses, tackles, interceptions, saves, yellow;
  final bool red, injured, started;
  final double rating, xg, xa;
  PlayerLine(this.playerId, this.side, this.minutes, this.goals, this.assists,
      this.shots, this.onTarget, this.passes, this.passOk, this.keyPasses,
      this.tackles, this.interceptions, this.saves, this.yellow, this.red,
      this.injured, this.started, this.rating, this.xg, this.xa);
}

class MatchResult {
  int hg = 0, ag = 0;
  bool extraTime = false;
  int pensH = -1, pensA = -1;
  double xgH = 0, xgA = 0;
  List<MatchEvent> events = [];
  List<int> statsH = [], statsA = [];
  List<PlayerLine> lines = [];
  List<int> goals = []; // triples playerId, minute, side
  int motm = -1;
  List<int> injuredIds = [];
}

/// Detailed, deterministic, tick-based match simulation (Level 1).
class MatchEngine {
  final MatchContext ctx;
  final Rng r;
  late final List<Side> sides;
  int tick = 0;
  int minute = 0;
  int ballSide = 0;
  double progress = 0.5; // possession side's progress towards goal (0-1)
  double lane = 50;
  String state = 'first'; // first, ht, second, et, pens, ft
  int stoppage1 = 2, stoppage2 = 4;
  int counterBonus = 0; // ticks of fast break remaining
  final List<MatchEvent> events = [];
  final List<Frame> frames = [];
  final List<int> goalLog = [];
  int pensH = -1, pensA = -1;
  bool extraTime = false;
  bool pausedAtHalf = false;
  bool interactive;

  MatchEngine(this.ctx, TeamSheet home, TeamSheet away, {this.interactive = false})
      : r = Rng(ctx.seed) {
    sides = [_side(0, home, ctx.homeMorale, ctx.homeTalent), _side(1, away, ctx.awayMorale, ctx.awayTalent)];
    stoppage1 = r.range(1, 4);
    stoppage2 = r.range(2, 6);
    ballSide = r.nextInt(2);
    _event('kickoff', -1, 'Kick-off: ${ctx.homeName} v ${ctx.awayName}. ${MatchContext.weatherNames[ctx.weather]} conditions.');
  }

  Side _side(int idx, TeamSheet sheet, double morale, double talent) {
    final s = Side(idx, List<Player>.from(sheet.bench), sheet.tactic.copy());
    final slots = sheet.tactic.slots;
    for (var i = 0; i < 11; i++) {
      final p = sheet.starters[i];
      if (p == null) continue;
      final m = MP(p, i, slots[i].pos, sheet.tactic.roleAt(i),
          sheet.tactic.slotDuties[i], sheet.tactic.slotInstr[i], p.condition,
          _formFactor(p, morale) * talent);
      s.onPitch.add(m);
      s.all.add(m);
    }
    final cohesion = idx == 0 ? ctx.homeCohesion : ctx.awayCohesion;
    s.teamMod = (cohesion - 60) / 1500 + (morale - 60) / 1500;
    if (idx == 0 && !ctx.neutral) s.teamMod += 0.012 + ctx.crowd * 0.012;
    return s;
  }

  double _formFactor(Player p, double teamMorale) {
    final consistency = p.attrs[A.consistency];
    final sd = (21 - consistency) / 220;
    var f = 1 + r.gaussian(0, sd);
    f += (p.morale - 60) / 900;
    if (ctx.importance > 0.7) {
      f += (p.attrs[A.importantMatches] - 10) / 400 + (p.attrs[A.pressure] - 10) / 500;
    }
    return f.clamp(0.8, 1.18);
  }

  bool get finished => state == 'ft';
  Side get home => sides[0];
  Side get away => sides[1];

  int get regulationEnd => 90 + stoppage2;

  void _event(String type, int side, String text, {int playerId = -1, int otherId = -1}) {
    events.add(MatchEvent(minute, type, side, text, playerId: playerId, otherId: otherId));
  }

  void _frame(String ev) {
    final x = ballSide == 0 ? progress * 100 : (1 - progress) * 100;
    frames.add(Frame(minute, ballSide, x, lane, ev));
  }

  /// Runs the whole match without interruption.
  MatchResult runToEnd() {
    while (!finished) {
      if (state == 'ht') resumeAfterHalfTime();
      step();
    }
    return result();
  }

  /// Advances one tick (~20 seconds of play). Returns events produced.
  List<MatchEvent> step() {
    final before = events.length;
    if (state == 'ft' || state == 'ht') return const [];
    tick++;
    final secs = tick * 20;
    minute = secs ~/ 60;
    final t = tick % 3 == 0;
    if (state == 'first' && minute >= 45 + stoppage1) {
      _halfTime();
      return events.sublist(before);
    }
    if (state == 'second' && minute >= 45 + 45 + stoppage1 + stoppage2) {
      _fullTimeOrExtra();
      return events.sublist(before);
    }
    if (state == 'et' && minute >= 45 + 45 + stoppage1 + stoppage2 + 31) {
      _endExtraTime();
      return events.sublist(before);
    }
    if (t) {
      _fatigue();
      _injuries();
      for (final s in sides) {
        final ai = s.idx == 0 ? ctx.homeAi : ctx.awayAi;
        if (ai) _aiManage(s);
      }
    }
    _act();
    return events.sublist(before);
  }

  int get displayMinute {
    if (state == 'first') return math.min(minute, 45);
    if (state == 'second') return math.min(minute - stoppage1, 90);
    if (state == 'et') return math.min(minute - stoppage1 - stoppage2, 120);
    return minute;
  }

  void _halfTime() {
    state = 'ht';
    _event('ht', -1, 'Half-time: ${ctx.homeName} ${home.goals}-${away.goals} ${ctx.awayName}.');
    for (final s in sides) {
      for (final m in s.onPitch) {
        m.cond = math.min(100, m.cond + 4 + m.p.attrs[A.naturalFitness] * 0.2);
      }
    }
    pausedAtHalf = true;
  }

  void resumeAfterHalfTime() {
    if (state != 'ht') return;
    state = extraTime ? 'et' : 'second';
    ballSide = 1 - ballSide;
    progress = 0.5;
    _event('kickoff', -1, 'The second half is under way.');
  }

  bool _levelForExtraTime() {
    if (!ctx.knockout) return false;
    if (ctx.secondLeg) {
      // aggregate: this match's home team played away in the first leg
      final aggH = home.goals + ctx.aggHome;
      final aggA = away.goals + ctx.aggAway;
      return aggH == aggA;
    }
    return home.goals == away.goals;
  }

  void _fullTimeOrExtra() {
    if (_levelForExtraTime() && !extraTime) {
      extraTime = true;
      state = 'et';
      _event('et', -1, 'Level after 90 minutes. Extra time!');
      for (final s in sides) {
        for (final m in s.onPitch) {
          m.cond = math.min(100, m.cond + 3);
        }
      }
      return;
    }
    _finish();
  }

  void _endExtraTime() {
    if (_levelForExtraTime()) {
      _penalties();
    }
    _finish();
  }

  void _finish() {
    state = 'ft';
    _event('ft', -1, 'Full-time: ${ctx.homeName} ${home.goals}-${away.goals} ${ctx.awayName}'
        '${pensH >= 0 ? ' ($pensH-$pensA on penalties)' : extraTime ? ' after extra time' : ''}.');
    _finalRatings();
  }

  void _penalties() {
    state = 'pens';
    _event('pens', -1, 'Penalty shoot-out!');
    final takers = sides.map((s) {
      final l = s.onPitch.where((m) => !m.red).toList()
        ..sort((a, b) => (b.eff(A.penalties) + b.eff(A.composure)).compareTo(a.eff(A.penalties) + a.eff(A.composure)));
      return l;
    }).toList();
    var h = 0, a = 0, kh = 0, ka = 0;
    var decided = false;
    for (var round = 0; round < 30 && !decided; round++) {
      for (var s = 0; s < 2; s++) {
        final list = takers[s];
        if (list.isEmpty) continue;
        final taker = list[round % list.length];
        final gk = sides[1 - s].keeper;
        final gkSkill = gk == null ? 8 : (gk.eff(A.reflexes) + gk.eff(A.oneOnOnes)) / 2;
        final pScore = (0.74 + (taker.eff(A.penalties) - gkSkill) * 0.012 +
                (taker.eff(A.composure) - 10) * 0.006 + (taker.p.attrs[A.pressure] - 10) * 0.004)
            .clamp(0.45, 0.93);
        final scored = r.chance(pScore);
        if (s == 0) {
          kh++;
          if (scored) h++;
        } else {
          ka++;
          if (scored) a++;
        }
        _event(scored ? 'pen_scored' : 'pen_missed', s,
            '${taker.p.shortName} ${scored ? 'scores' : r.chance(0.5) ? 'is denied by the keeper' : 'misses the target'} ($h-$a).',
            playerId: taker.p.id);
        if (round < 5) {
          final rh = 5 - kh, ra = 5 - ka;
          if (h + rh < a || a + ra < h) {
            decided = true;
            break;
          }
        }
      }
      if (round >= 4 && kh == ka && h != a) decided = true;
    }
    if (h == a) {
      if (r.chance(0.5)) h++; else a++;
    }
    pensH = h;
    pensA = a;
  }

  // ------------------------------------------------------------- fatigue
  void _fatigue() {
    final heat = ctx.weather == 4 ? 1.35 : 1.0;
    for (final s in sides) {
      final press = (s.tactic.pressing + s.tactic.engagement) / 8;
      final tempo = s.tactic.tempo / 4;
      for (final m in s.onPitch) {
        if (m.pos == Pos.gk) {
          m.cond -= 0.05;
          continue;
        }
        var drain = (0.20 + 0.16 * press + 0.08 * tempo) * (26 - m.p.attrs[A.stamina]) / 15 * heat;
        if ((m.instr & II.pressMore) != 0) drain *= 1.12;
        if (m.role.runs > 1.3) drain *= 1.08;
        m.cond = math.max(5, m.cond - drain);
      }
    }
  }

  void _injuries() {
    final pitchF = ctx.pitch < 50 ? 1.3 : 1.0;
    for (final s in sides) {
      for (final m in s.onPitch) {
        if (m.injured) continue;
        final prone = m.p.attrs[A.injuryProneness] / 9;
        final tired = m.cond < 55 ? 1.8 : (m.cond < 70 ? 1.3 : 1.0);
        final p = 0.00026 * prone * tired * pitchF * (1 + m.p.injuryLoad / 60);
        if (r.chance(p)) {
          _injure(s, m);
        }
      }
    }
  }

  void _injure(Side s, MP m) {
    m.injured = true;
    m.rating -= 0.2;
    _event('injury', s.idx, '${m.p.shortName} is down injured and needs treatment.', playerId: m.p.id);
  }

  // --------------------------------------------------------------- AI
  void _aiManage(Side s) {
    final other = sides[1 - s.idx];
    final diff = s.goals - other.goals;
    final dm = displayMinute;
    // Injury substitutions immediately.
    for (final m in List<MP>.from(s.onPitch)) {
      if (m.injured && s.subsUsed < 5) {
        _autoSub(s, m);
      }
    }
    if (dm >= 58 && dm % 8 == 0 && s.subsUsed < 5) {
      MP? worst;
      var worstScore = 1e9;
      for (final m in s.onPitch) {
        if (m.pos == Pos.gk) continue;
        final sc = m.cond + m.rating * 6;
        if (sc < worstScore) {
          worstScore = sc;
          worst = m;
        }
      }
      if (worst != null && (worst.cond < 68 || worst.rating < 6.0 || (dm >= 75 && s.subsUsed < 3))) {
        _autoSub(s, worst, attacking: diff < 0, defensive: diff > 0 && dm > 75);
      }
    }
    // Tactical reactions.
    if (dm == 70 && diff < 0 && s.tactic.mentality < 4) {
      s.tactic.mentality++;
      _event('tactic', s.idx, '${s.idx == 0 ? ctx.homeName : ctx.awayName} push more players forward.');
    }
    if (dm == 82 && diff > 0 && s.tactic.mentality > 1) {
      s.tactic.mentality--;
      _event('tactic', s.idx, '${s.idx == 0 ? ctx.homeName : ctx.awayName} drop deeper to protect the lead.');
    }
  }

  void _autoSub(Side s, MP out, {bool attacking = false, bool defensive = false}) {
    if (s.bench.isEmpty) return;
    Pos target = out.pos;
    if (attacking && out.pos.line == 1 && out.pos != Pos.dc) target = Pos.mr;
    Player? best;
    var bestSc = -1.0;
    for (final b in s.bench) {
      if (!b.available) continue;
      if (out.pos == Pos.gk && b.pos != Pos.gk) continue;
      if (out.pos != Pos.gk && b.pos == Pos.gk) continue;
      final sc = b.abilityAt(target).toDouble() * (0.7 + b.condition / 330);
      if (sc > bestSc) {
        bestSc = sc;
        best = b;
      }
    }
    if (best != null) substitute(s.idx, out.p.id, best.id);
  }

  /// Makes a substitution. Returns false if not allowed.
  bool substitute(int sideIdx, int outId, int inId) {
    final s = sides[sideIdx];
    if (s.subsUsed >= 5 || state == 'ft') return false;
    final out = s.onPitch.where((m) => m.p.id == outId).toList();
    final inc = s.bench.where((p) => p.id == inId).toList();
    if (out.isEmpty || inc.isEmpty) return false;
    final o = out.first;
    final pl = inc.first;
    final m = MP(pl, o.slot, o.pos, o.role, o.duty, o.instr, pl.condition, _formFactor(pl, 65));
    m.minOn = displayMinute;
    o.minOff = displayMinute;
    o.active = false;
    s.onPitch[s.onPitch.indexOf(o)] = m;
    s.all.add(m);
    s.bench.remove(pl);
    s.subsUsed++;
    _event('sub', sideIdx, 'Substitution: ${pl.shortName} replaces ${o.p.shortName}.', playerId: pl.id, otherId: o.p.id);
    return true;
  }

  /// Applies a tactical change (live).
  void setTactic(int sideIdx, Tactic t) {
    final s = sides[sideIdx];
    s.tactic = t;
    final slots = t.slots;
    for (final m in s.onPitch) {
      if (m.slot < slots.length) {
        m.pos = slots[m.slot].pos;
        m.role = t.roleAt(m.slot);
        m.duty = t.slotDuties[m.slot];
        m.instr = t.slotInstr[m.slot];
      }
    }
    _event('tactic', sideIdx, 'Tactical change: ${t.formationName}, ${mentalityNames[t.mentality]} mentality.');
  }

  /// Half-time / pre-match team talk. type: 0 praise, 1 encourage, 2 calm, 3 demand more, 4 criticise.
  String teamTalk(int sideIdx, int type, double managerMotivation) {
    final s = sides[sideIdx];
    final diff = s.goals - sides[1 - sideIdx].goals;
    final skill = managerMotivation / 20;
    var good = 0, bad = 0;
    for (final m in s.onPitch) {
      final temper = m.p.attrs[A.temperament];
      final det = m.p.attrs[A.determination];
      double delta;
      switch (type) {
        case 0:
          delta = diff >= 0 ? 0.025 : -0.01;
          break;
        case 1:
          delta = diff <= 0 ? 0.02 : 0.008;
          break;
        case 2:
          delta = diff > 0 || ctx.importance > 0.7 ? 0.02 : 0.0;
          break;
        case 3:
          delta = diff < 0 ? (det > 12 ? 0.035 : 0.01) : (diff == 0 ? 0.012 : -0.01);
          break;
        default:
          delta = diff < 0 ? (temper > 12 ? 0.03 : -0.03) : -0.035;
      }
      delta *= 0.6 + skill * 0.8;
      m.form = (m.form + delta).clamp(0.8, 1.2);
      if (delta > 0.005) good++;
      if (delta < -0.005) bad++;
    }
    if (good > bad * 2) return 'The players look fired up.';
    if (bad > good) return 'Some players reacted badly to your words.';
    return 'The team talk had a mixed reaction.';
  }

  // ----------------------------------------------------------- actions
  double _lineWeight(MP m, double p, bool attacking) {
    final line = m.pos.line;
    if (attacking) {
      double w;
      if (p < 0.33) {
        w = const [0.35, 1.6, 1.0, 0.25][line];
      } else if (p < 0.66) {
        w = const [0.02, 0.55, 1.6, 0.9][line];
      } else if (p < 0.85) {
        w = const [0.0, 0.35, 1.0, 1.6][line];
      } else {
        w = const [0.0, 0.2, 0.8, 2.0][line];
      }
      if (p >= 0.66) {
        w *= m.role.runs;
        if (m.duty == 2) w *= 1.25;
        if (m.duty == 0) w *= 0.6;
        if ((m.instr & II.getForward) != 0) w *= 1.3;
        if ((m.instr & II.stayBack) != 0) w *= 0.4;
      }
      return w;
    } else {
      if (p < 0.33) return const [0.0, 0.1, 0.8, 1.6][line] * m.role.press;
      if (p < 0.66) return const [0.0, 0.6, 1.6, 0.6][line] * m.role.defend;
      return const [0.3, 1.8, 0.8, 0.2][line] * m.role.defend;
    }
  }

  MP _pick(Side s, double p, bool attacking, {MP? exclude}) {
    final list = s.onPitch.where((m) => !m.red && m != exclude).toList();
    if (list.isEmpty) return s.onPitch.first;
    final w = list.map((m) => _lineWeight(m, p, attacking)).toList();
    return list[r.weighted(w)];
  }

  double _passSkill(MP m) => (m.eff(A.passing) * 2 + m.eff(A.firstTouch) + m.eff(A.decisions) + m.eff(A.composure) + m.eff(A.technique)) / 6;
  double _pressSkill(MP m) => (m.eff(A.workRate) + m.eff(A.aggression) + m.eff(A.anticipation) + m.eff(A.pace)) / 4;
  double _defSkill(MP m) => (m.eff(A.tackling) * 2 + m.eff(A.positioning) + m.eff(A.marking) + m.eff(A.anticipation) + m.eff(A.concentration)) / 6;
  double _dribSkill(MP m) => (m.eff(A.dribbling) * 2 + m.eff(A.agility) + m.eff(A.balance) + m.eff(A.pace) + m.eff(A.flair) + m.eff(A.technique)) / 7;

  double _envPassMod() {
    var m = 0.0;
    if (ctx.weather == 1) m -= 0.015;
    if (ctx.weather == 2) m -= 0.035;
    if (ctx.weather == 3) m -= 0.045;
    if (ctx.weather == 5) m -= 0.01;
    if (ctx.pitch < 50) m -= 0.03;
    if (ctx.pitch < 30) m -= 0.03;
    return m;
  }

  double _numbersMod(Side s) => (s.onPitch.where((m) => !m.red).length - 11) * 0.03;

  void _act() {
    final att = sides[ballSide];
    final def = sides[1 - ballSide];
    att.poss++;
    final at = att.tactic;
    final p = progress;
    final mod = att.teamMod - def.teamMod + _numbersMod(att) - _numbersMod(def) + _envPassMod();

    // Recycling possession (keeps the ball, slows play).
    final recycle = 0.1 + 0.06 * (2 - at.tempo) + 0.05 * (2 - at.passing) + (at.buildFromBack ? 0.03 : 0) -
        0.03 * (at.mentality - 2);
    if (counterBonus <= 0 && r.chance(recycle.clamp(0.02, 0.35))) {
      final passer = _pick(att, p, true);
      final ok = r.chance((0.93 + mod).clamp(0.7, 0.98));
      _countPass(att, passer, ok, r.range(2, 4));
      if (ok) {
        progress = math.max(0.12, p - r.rangeD(0.0, 0.08));
        _frame('pass');
      } else {
        _turnover(att, def, passer, null);
      }
      return;
    }

    if (p < 0.33) {
      _buildUp(att, def, mod);
    } else if (p < 0.66) {
      _midfield(att, def, mod);
    } else if (p < 0.85) {
      _finalThirdAct(att, def, mod);
    } else {
      _box(att, def, mod);
    }
    if (counterBonus > 0) counterBonus--;
  }

  void _countPass(Side s, MP m, bool ok, int count) {
    s.passes += count;
    m.passes += count;
    if (ok) {
      s.passOk += count;
      m.passOk += count;
      m.rating += 0.004 * count;
    } else {
      s.passOk += count - 1;
      m.passOk += count - 1;
      m.rating -= 0.04;
    }
  }

  void _buildUp(Side att, Side def, double mod) {
    final at = att.tactic, dt = def.tactic;
    final pressInt = (dt.pressing + dt.engagement) / 8;
    final longProb = 0.06 + 0.1 * math.max(0, at.passing - 2) + (at.style == 6 || at.style == 10 ? 0.15 : 0);
    if (r.chance(longProb)) {
      final passer = _pick(att, progress, true);
      final target = _pick(att, 0.7, true, exclude: passer);
      final defender = _pick(def, 0.7, false);
      final aer = (target.eff(A.heading) + target.eff(A.jumping) + target.eff(A.strength)) / 3;
      final daer = (defender.eff(A.heading) + defender.eff(A.jumping) + defender.eff(A.strength)) / 3;
      final ok = r.chance((0.4 + (passer.eff(A.longPassing) - 10) * 0.012 + (aer - daer) * 0.02 + mod - (ctx.weather == 5 ? 0.05 : 0)).clamp(0.12, 0.8));
      _countPass(att, passer, ok, 1);
      if (ok) {
        progress = r.rangeD(0.55, 0.72);
        lane = r.rangeD(25, 75);
        _frame('long');
      } else {
        defender.rating += 0.05;
        def.interceptions++;
        defender.interceptions++;
        _switch(def, 1 - r.rangeD(0.55, 0.7));
        _frame('turnover');
      }
      return;
    }
    final passer = _pick(att, progress, true);
    final presser = _pick(def, progress, false);
    var skill = _passSkill(passer);
    if (at.buildFromBack) skill += 0.6;
    final pressure = _pressSkill(presser) * (0.4 + pressInt);
    var chance = 0.9 + (skill - pressure) * 0.018 - 0.07 * pressInt + mod - 0.012 * (at.tempo - 2);
    if (at.passing <= 1) chance += 0.02;
    final ok = r.chance(chance.clamp(0.6, 0.98));
    _countPass(att, passer, ok, r.range(2, 4));
    if (ok) {
      progress += r.rangeD(0.07, 0.17) * (1 + 0.08 * (at.tempo - 2) + 0.06 * (at.passing - 2));
      lane = (lane + r.gaussian(0, 18)).clamp(5, 95);
      _frame('pass');
    } else {
      presser.rating += 0.07;
      def.interceptions++;
      presser.interceptions++;
      // Losing the ball high up the pitch is dangerous.
      _turnover(att, def, passer, presser, highPress: true);
    }
  }

  void _midfield(Side att, Side def, double mod) {
    final at = att.tactic, dt = def.tactic;
    final carrier = _pick(att, progress, true);
    final wThrough = 0.12 + 0.06 * math.max(0, at.passing - 2) + 0.08 * (dt.defLine - 2) + (counterBonus > 0 ? 0.25 : 0);
    final wDrib = 0.22 * carrier.role.dribble * ((carrier.instr & II.dribbleMore) != 0 ? 1.5 : 1) * (carrier.eff(A.flair) / 12);
    final wWide = 0.1 + 0.05 * at.width;
    final wShot = progress > 0.58 ? 0.025 * carrier.role.shoot * (carrier.eff(A.longShots) / 12) * (1 + 0.15 * (at.mentality - 2)) : 0.0;
    final wPass = 1.0 + 0.15 * (2 - at.passing);
    final choice = r.weighted([wPass, wThrough, wDrib, wWide, wShot]);
    final defender = _pick(def, progress, false);
    switch (choice) {
      case 0:
      case 3:
        final skill = _passSkill(carrier);
        final dskill = (defender.eff(A.anticipation) + defender.eff(A.positioning) + defender.eff(A.workRate)) / 3;
        var c = 0.8 + (skill - dskill) * 0.018 + mod - 0.012 * (at.tempo - 2) - 0.015 * (dt.pressing - 2);
        if (choice == 3) c += 0.02 * (at.width - dt.defWidth);
        final ok = r.chance(c.clamp(0.5, 0.97));
        _countPass(att, carrier, ok, r.range(2, 4));
        if (ok) {
          progress += r.rangeD(0.07, 0.17) * (1 + 0.08 * (at.tempo - 2));
          lane = choice == 3 ? (r.chance(0.5) ? r.rangeD(5, 20) : r.rangeD(80, 95)) : (lane + r.gaussian(0, 15)).clamp(5, 95);
          _frame('pass');
        } else {
          defender.rating += 0.05;
          def.interceptions++;
          defender.interceptions++;
          _turnover(att, def, carrier, defender);
        }
        break;
      case 1:
        _throughBall(att, def, carrier, mod);
        break;
      case 2:
        _dribble(att, def, carrier, defender, mod);
        break;
      default:
        _shot(att, def, carrier, null, r.rangeD(0.02, 0.04), 'long');
    }
  }

  void _throughBall(Side att, Side def, MP passer, double mod) {
    final dt = def.tactic;
    final runner = _pick(att, 0.9, true, exclude: passer);
    final defs = def.onPitch.where((m) => m.pos.line == 1 && !m.red).toList();
    final defPace = defs.isEmpty ? 8.0 : defs.map((m) => (m.eff(A.pace) + m.eff(A.acceleration)) / 2).reduce((a, b) => a + b) / defs.length;
    final defRead = defs.isEmpty ? 8.0 : defs.map((m) => (m.eff(A.anticipation) + m.eff(A.positioning) + m.eff(A.concentration)) / 3).reduce((a, b) => a + b) / defs.length;
    final runPace = (runner.eff(A.pace) + runner.eff(A.acceleration)) / 2;
    final vision = (passer.eff(A.vision) * 2 + passer.eff(A.passing)) / 3;
    var c = 0.2 + (vision - 10) * 0.012 + (runPace - defPace) * 0.02 * (0.6 + dt.defLine * 0.25) +
        (dt.defLine - 2) * 0.04 - (defRead - 10) * 0.01 + mod + (counterBonus > 0 ? 0.08 : 0);
    if (dt.defLine <= 1) c -= 0.05;
    _countPass(att, passer, true, 1);
    if (r.chance(c.clamp(0.05, 0.6))) {
      // Offside trap check.
      final trap = dt.offsideTrap ? 0.25 + (defRead - 10) * 0.02 : 0.08;
      if (r.chance(trap.clamp(0.03, 0.45))) {
        att.offsides++;
        _event('offside', att.idx, '${runner.p.shortName} is caught offside.', playerId: runner.p.id);
        _switch(def, 0.15);
        _frame('offside');
        return;
      }
      passer.keyPasses++;
      att.keyPasses++;
      passer.rating += 0.12;
      progress = 0.9;
      lane = r.rangeD(35, 65);
      _frame('through');
      _event('chance', att.idx, '${passer.p.shortName} slides a pass through for ${runner.p.shortName}...', playerId: runner.p.id);
      _shot(att, def, runner, passer, r.rangeD(0.26, 0.42), 'oneOnOne');
    } else {
      _turnover(att, def, passer, null);
    }
  }

  void _dribble(Side att, Side def, MP carrier, MP defender, double mod) {
    final c = 0.47 + (_dribSkill(carrier) - _defSkill(defender)) * 0.025 + mod;
    if (r.chance(c.clamp(0.15, 0.85))) {
      carrier.rating += 0.06;
      progress += r.rangeD(0.1, 0.2);
      // Tactical foul to stop a dangerous run.
      if (r.chance(0.08 + defender.eff(A.aggression) / 200 + def.tactic.tackling * 0.02)) {
        _foul(def, att, defender, carrier);
        return;
      }
      _frame('dribble');
    } else {
      defender.tackles++;
      def.tackles++;
      defender.rating += 0.08;
      carrier.rating -= 0.04;
      if (r.chance(0.1 * ctx.refStrictness * (0.7 + def.tactic.tackling * 0.3) * defender.eff(A.aggression) / 10)) {
        _foul(def, att, defender, carrier);
        return;
      }
      _turnover(att, def, carrier, defender);
    }
  }

  void _finalThirdAct(Side att, Side def, double mod) {
    final at = att.tactic, dt = def.tactic;
    final carrier = _pick(att, progress, true);
    final wide = lane < 25 || lane > 75;
    final lowBlock = dt.defLine <= 1 && dt.engagement <= 1;
    final wCross = (wide ? 0.55 : 0.12) + 0.06 * at.width + (at.fullbacks == 1 ? 0.08 : 0) + 0.1 * (carrier.role.cross - 1);
    final wPass = 0.85 + (at.passing <= 1 ? 0.15 : 0);
    final wDrib = 0.3 * carrier.role.dribble * ((carrier.instr & II.dribbleMore) != 0 ? 1.5 : 1);
    final wShot = (0.12 + 0.04 * (at.mentality - 2) + (lowBlock ? 0.08 : 0)) * carrier.role.shoot *
        ((carrier.instr & II.shootMore) != 0 ? 1.6 : 1) * (carrier.eff(A.longShots) / 11);
    final wThrough = 0.18 + (counterBonus > 0 ? 0.2 : 0);
    final choice = r.weighted([wCross, wPass, wDrib, wShot, wThrough]);
    final defender = _pick(def, progress, false);
    switch (choice) {
      case 0:
        _cross(att, def, carrier, mod, false);
        break;
      case 1:
        final skill = _passSkill(carrier);
        final dskill = _defSkill(defender);
        var c = 0.56 + (skill - dskill) * 0.02 + mod - (lowBlock ? 0.08 : 0) - 0.01 * (at.tempo - 2);
        if (at.passing <= 1) c += 0.03;
        final ok = r.chance(c.clamp(0.25, 0.9));
        _countPass(att, carrier, ok, r.range(1, 3));
        if (ok) {
          carrier.keyPasses++;
          att.keyPasses++;
          carrier.rating += 0.06;
          progress = r.rangeD(0.86, 0.95);
          lane = r.rangeD(30, 70);
          _frame('pass');
          _pendingAssist = carrier;
        } else {
          defender.interceptions++;
          def.interceptions++;
          defender.rating += 0.06;
          _turnover(att, def, carrier, defender);
        }
        break;
      case 2:
        _dribble(att, def, carrier, defender, mod);
        if (progress > 0.85 && ballSide == att.idx) _pendingAssist = null;
        break;
      case 3:
        _shot(att, def, carrier, null, r.rangeD(0.025, 0.065), 'long');
        break;
      default:
        _throughBall(att, def, carrier, mod);
    }
  }

  MP? _pendingAssist;

  void _box(Side att, Side def, double mod) {
    final shooter = _pickShooter(att);
    final dt = def.tactic;
    final lowBlock = dt.defLine <= 1 && dt.engagement <= 1;
    final defs = def.onPitch.where((m) => m.pos.line == 1 && !m.red).toList();
    final mark = defs.isEmpty ? 8.0 : defs.map((m) => (m.eff(A.marking) + m.eff(A.positioning)) / 2).reduce((a, b) => a + b) / defs.length;
    if (r.chance(0.18)) {
      // Cut-back or extra pass for a better chance.
      final passer = shooter;
      final recv = _pickShooter(att, exclude: passer);
      final ok = r.chance((0.55 + (_passSkill(passer) - mark) * 0.02 + mod).clamp(0.2, 0.85));
      _countPass(att, passer, ok, 1);
      if (ok) {
        passer.keyPasses++;
        att.keyPasses++;
        _shot(att, def, recv, passer, r.rangeD(0.14, 0.32) - (lowBlock ? 0.03 : 0), 'box');
      } else {
        _turnover(att, def, passer, null);
      }
      return;
    }
    var xg = r.rangeD(0.07, 0.2) - (mark - 10) * 0.006 - (lowBlock ? 0.025 : 0);
    if (counterBonus > 0) xg += 0.05;
    _shot(att, def, shooter, _pendingAssist, xg.clamp(0.03, 0.45), 'box');
  }

  MP _pickShooter(Side s, {MP? exclude}) {
    final list = s.onPitch.where((m) => !m.red && m != exclude && m.pos != Pos.gk).toList();
    final w = list.map((m) {
      var x = const [0.0, 0.15, 0.6, 1.6][m.pos.line] * m.role.shoot;
      if ((m.instr & II.shootMore) != 0) x *= 1.4;
      x *= 0.6 + m.eff(A.finishing) / 25;
      return x;
    }).toList();
    return list[r.weighted(w)];
  }

  void _cross(Side att, Side def, MP crosser, double mod, bool setPiece) {
    final at = att.tactic, dt = def.tactic;
    att.crosses++;
    crosser.passes++;
    att.passes++;
    final target = _pickShooter(att, exclude: crosser);
    final defs = def.onPitch.where((m) => m.pos.line == 1 && !m.red).toList();
    final defender = defs.isEmpty ? _pick(def, 0.9, false) : defs[r.nextInt(defs.length)];
    final aer = (target.eff(A.heading) + target.eff(A.jumping) + target.eff(A.strength) + target.eff(A.bravery)) / 4;
    final daer = (defender.eff(A.heading) + defender.eff(A.jumping) + defender.eff(A.marking) + defender.eff(A.positioning)) / 4;
    final gk = def.keeper;
    final command = gk == null ? 8 : (gk.eff(A.commandOfArea) + gk.eff(A.aerial)) / 2;
    var c = 0.27 + (crosser.eff(A.crossing) - 10) * 0.014 + (aer - daer) * 0.02 + 0.025 * (at.width - dt.defWidth) -
        (command - 10) * 0.008 + mod * 0.5 - (ctx.weather == 5 ? 0.04 : 0);
    if (at.crossType == 1) c += 0.03;
    if (at.crossType == 3) c += (aer - 10) * 0.01;
    if (setPiece) c += (crosser.eff(A.setPieces) - 10) * 0.012;
    if (r.chance(c.clamp(0.08, 0.6))) {
      att.crossOk++;
      crosser.passOk++;
      att.passOk++;
      crosser.keyPasses++;
      att.keyPasses++;
      progress = 0.94;
      lane = r.rangeD(40, 60);
      _frame('cross');
      final header = at.crossType != 1 && r.chance(0.7);
      final xg = header ? r.rangeD(0.05, 0.14) + (aer - daer) * 0.006 : r.rangeD(0.08, 0.2);
      _shot(att, def, target, crosser, xg.clamp(0.03, 0.35), header ? 'header' : 'volley');
    } else {
      defender.rating += 0.05;
      if (r.chance(0.32)) {
        _corner(att, def);
      } else {
        _switch(def, r.rangeD(0.1, 0.3));
        _frame('clear');
      }
    }
  }

  void _corner(Side att, Side def) {
    att.corners++;
    _event('corner', att.idx, 'Corner to ${att.idx == 0 ? ctx.homeName : ctx.awayName}.');
    final takerId = att.tactic.cornerTaker;
    MP taker = att.onPitch.firstWhere((m) => m.p.id == takerId && !m.red,
        orElse: () => att.onPitch.where((m) => !m.red).reduce((a, b) => a.eff(A.setPieces) + a.eff(A.crossing) >= b.eff(A.setPieces) + b.eff(A.crossing) ? a : b));
    lane = r.chance(0.5) ? 2 : 98;
    progress = 0.97;
    _frame('corner');
    if (att.tactic.corners == 3 && r.chance(0.6)) {
      // Short corner: retain possession in the final third.
      progress = 0.8;
      return;
    }
    final zonal = def.tactic.defCorners == 0;
    final mod = (att.tactic.corners == 1 || att.tactic.corners == 2) ? 0.02 : 0.0;
    _cross(att, def, taker, mod - (zonal ? 0.01 : 0), true);
  }

  void _foul(Side fouler, Side victimSide, MP f, MP v) {
    fouler.fouls++;
    f.fouls++;
    f.rating -= 0.06;
    final p = victimSide.idx == ballSide ? progress : 1 - progress;
    var cardP = (0.1 + (f.eff(A.aggression) - 10) * 0.01) * ctx.refStrictness;
    if (p > 0.6) cardP += 0.08; // cynical foul near goal
    final reds = r.chance(0.006 * ctx.refStrictness);
    if (reds) {
      _sendOff(fouler, f, 'is shown a straight red card');
    } else if (r.chance(cardP.clamp(0.02, 0.5))) {
      f.yellow++;
      fouler.yellows++;
      f.rating -= 0.3;
      if (f.yellow >= 2) {
        _sendOff(fouler, f, 'receives a second yellow card and is sent off');
      } else {
        _event('yellow', fouler.idx, '${f.p.shortName} is booked for a foul on ${v.p.shortName}.', playerId: f.p.id);
      }
    }
    if (r.chance(0.02)) _injure(victimSide, v);
    ballSide = victimSide.idx;
    if (p > 0.86) {
      // Penalty (subject to VAR).
      if (ctx.varOn && r.chance(0.12)) {
        _event('var', -1, 'VAR review... no penalty, the challenge was outside the box.');
        progress = 0.8;
        _freeKick(victimSide, fouler);
        return;
      }
      _penalty(victimSide, fouler);
    } else if (p > 0.68) {
      progress = math.max(p, 0.72);
      _freeKick(victimSide, fouler);
    } else {
      progress = p;
      _frame('foul');
    }
  }

  void _sendOff(Side s, MP m, String how) {
    m.red = true;
    m.rating -= 1.5;
    m.minOff = displayMinute;
    m.active = false;
    s.reds++;
    s.onPitch.remove(m);
    _event('red', s.idx, '${m.p.shortName} $how!', playerId: m.p.id);
    final ai = s.idx == 0 ? ctx.homeAi : ctx.awayAi;
    if (ai && m.pos.line == 1 && s.subsUsed < 5) {
      // Reshape: bring on a defender for an attacker.
      final atk = s.onPitch.where((x) => x.pos.line == 3).toList();
      final defBench = s.bench.where((b) => b.pos.line == 1 && b.available).toList();
      if (atk.isNotEmpty && defBench.isNotEmpty) {
        final out = atk.first;
        substitute(s.idx, out.p.id, defBench.first.id);
        final newM = s.onPitch.firstWhere((x) => x.p.id == defBench.first.id);
        newM.pos = m.pos;
      }
    }
  }

  void _freeKick(Side att, Side def) {
    final fkId = att.tactic.freeKickTaker;
    final taker = att.onPitch.firstWhere((m) => m.p.id == fkId && !m.red,
        orElse: () => att.onPitch.where((m) => !m.red).reduce((a, b) => a.eff(A.setPieces) >= b.eff(A.setPieces) ? a : b));
    _frame('freekick');
    final shoot = att.tactic.freeKicks == 1 || (att.tactic.freeKicks == 0 && r.chance(0.45));
    if (shoot && progress > 0.7) {
      final xg = 0.04 + (taker.eff(A.setPieces) - 10) * 0.004;
      _shot(att, def, taker, null, xg.clamp(0.02, 0.1), 'freekick');
    } else {
      _cross(att, def, taker, 0.0, true);
    }
  }

  void _penalty(Side att, Side def) {
    final pid = att.tactic.penaltyTaker;
    final taker = att.onPitch.firstWhere((m) => m.p.id == pid && !m.red,
        orElse: () => att.onPitch.where((m) => !m.red).reduce((a, b) => a.eff(A.penalties) + a.eff(A.composure) >= b.eff(A.penalties) + b.eff(A.composure) ? a : b));
    _event('penalty', att.idx, 'Penalty to ${att.idx == 0 ? ctx.homeName : ctx.awayName}! ${taker.p.shortName} steps up...');
    progress = 0.9;
    lane = 50;
    _shot(att, def, taker, null, 0.76, 'penalty');
  }

  void _shot(Side att, Side def, MP shooter, MP? assister, double xg, String type) {
    // Global calibration: keeps full-engine scoring in line with real top leagues
    // (about 2.7 goals and 25 shots per match).
    if (type != 'penalty') xg *= 0.72;
    att.shots++;
    shooter.shots++;
    att.xg += xg;
    shooter.xg += xg;
    if (assister != null && assister != shooter) assister.xa += xg;
    if (xg >= 0.25) att.bigCh++;
    _frame('shot');
    final gk = def.keeper;
    double gkSkill;
    if (gk == null) {
      gkSkill = 2;
    } else if (type == 'oneOnOne' || type == 'penalty') {
      gkSkill = (gk.eff(A.oneOnOnes) * 2 + gk.eff(A.reflexes) + gk.eff(A.gkPositioning)) / 4;
    } else {
      gkSkill = (gk.eff(A.reflexes) * 2 + gk.eff(A.handling) + gk.eff(A.gkPositioning) * 2) / 5;
    }
    double fin;
    if (type == 'header') {
      fin = (shooter.eff(A.heading) * 2 + shooter.eff(A.jumping)) / 3;
    } else if (type == 'long' || type == 'freekick') {
      fin = type == 'freekick' ? shooter.eff(A.setPieces) : shooter.eff(A.longShots);
    } else if (type == 'penalty') {
      fin = (shooter.eff(A.penalties) * 2 + shooter.eff(A.composure)) / 3;
    } else {
      fin = (shooter.eff(A.finishing) * 2 + shooter.eff(A.composure) + shooter.eff(A.technique)) / 4;
    }
    final ff = 0.5 + fin / 20 * 0.85;
    final gf = 1.17 - gkSkill / 20 * 0.34;
    final goalP = (xg * ff * gf).clamp(0.005, 0.95);
    final blockP = type == 'penalty' || type == 'oneOnOne' ? 0.0 : (type == 'long' ? 0.32 : 0.18) + (def.tactic.defLine <= 1 ? 0.05 : 0);
    final name = shooter.p.shortName;
    if (r.chance(blockP)) {
      att.blocked++;
      final blocker = _pick(def, 0.9, false);
      blocker.rating += 0.06;
      _event('blocked', att.idx, _pickLine(['$name\'s shot is blocked by ${blocker.p.shortName}.', 'Brave block from ${blocker.p.shortName} to deny $name.']), playerId: shooter.p.id);
      if (r.chance(0.4)) {
        _corner(att, def);
      } else {
        _switch(def, 0.12);
      }
      return;
    }
    final cond = goalP / (1 - blockP);
    if (r.chance(cond)) {
      // VAR check on goals.
      if (ctx.varOn && type != 'penalty' && r.chance(0.035)) {
        _event('var', att.idx, 'VAR: $name\'s goal is ruled out for offside!');
        att.offsides++;
        _switch(def, 0.1);
        return;
      }
      _goal(att, def, shooter, assister, xg, type);
      return;
    }
    final onTargetP = type == 'penalty' ? 0.75 : (0.31 + (fin - 10) * 0.012).clamp(0.16, 0.52);
    if (r.chance(onTargetP)) {
      att.onT++;
      shooter.onTarget++;
      shooter.rating += 0.06;
      if (gk != null) {
        gk.saves++;
        gk.rating += 0.22 + xg * 0.8;
      }
      def.saves++;
      _event('save', att.idx, _pickLine([
        type == 'penalty' ? 'Penalty saved! ${gk?.p.shortName ?? 'The keeper'} guesses right against $name.' : '${gk?.p.shortName ?? 'The keeper'} saves from $name.',
        '$name forces a fine save from ${gk?.p.shortName ?? 'the keeper'}.',
        'Good stop by ${gk?.p.shortName ?? 'the goalkeeper'} to keep out $name\'s effort.',
      ]), playerId: shooter.p.id);
      final rr = r.nextDouble();
      if (rr < 0.28) {
        _corner(att, def);
      } else if (rr < 0.42) {
        progress = 0.88; // rebound
      } else {
        _switch(def, 0.06);
      }
    } else {
      if (xg >= 0.3) shooter.rating -= 0.25;
      _event('miss', att.idx, _pickLine([
        '$name fires wide.', '$name\'s effort flies over the bar.',
        if (xg >= 0.3) 'Big chance missed! $name should have scored.',
        if (type == 'header') '$name heads wide.',
      ]), playerId: shooter.p.id);
      _switch(def, 0.06);
    }
  }

  String _pickLine(List<String> l) => l[r.nextInt(l.length)];

  void _goal(Side att, Side def, MP scorer, MP? assister, double xg, String type) {
    att.goals++;
    att.onT++;
    scorer.onTarget++;
    scorer.goals++;
    scorer.rating += 1.0;
    final dm = displayMinute;
    goalLog.addAll([scorer.p.id, dm, att.idx]);
    if (assister != null && assister != scorer) {
      assister.assists++;
      assister.rating += 0.6;
    }
    for (final m in def.onPitch) {
      if (m.pos.line <= 1) m.rating -= m.pos == Pos.gk ? 0.25 : 0.12;
    }
    final teamName = att.idx == 0 ? ctx.homeName : ctx.awayName;
    final how = switch (type) {
      'header' => 'with a powerful header',
      'penalty' => 'from the penalty spot',
      'freekick' => 'with a superb free kick',
      'long' => 'with a long-range strike',
      'oneOnOne' => 'one-on-one with the keeper',
      _ => _pickLine(['with a low finish', 'into the bottom corner', 'with a composed finish', 'into the roof of the net']),
    };
    _event('goal', att.idx,
        'GOAL! $teamName ${home.goals}-${away.goals}. ${scorer.p.name} scores $how${assister != null && assister != scorer ? ', assisted by ${assister.p.shortName}' : ''}.',
        playerId: scorer.p.id, otherId: assister?.p.id ?? -1);
    _frame('goal');
    _pendingAssist = null;
    ballSide = def.idx;
    progress = 0.5;
    lane = 50;
    counterBonus = 0;
    // Morale swing.
    for (final m in att.onPitch) {
      m.form = math.min(1.2, m.form + 0.005);
    }
  }

  void _switch(Side newSide, double newProgress) {
    ballSide = newSide.idx;
    progress = newProgress.clamp(0.02, 0.98);
    _pendingAssist = null;
  }

  void _turnover(Side att, Side def, MP loser, MP? winner, {bool highPress = false}) {
    final at = att.tactic, dt = def.tactic;
    final p = progress;
    // Counter-press: win the ball straight back in the opponent half.
    if (at.counterPress && p > 0.5) {
      final pressers = att.onPitch.where((m) => m.pos.line >= 2).toList();
      final q = pressers.isEmpty ? 10.0 : pressers.map(_pressSkill).reduce((a, b) => a + b) / pressers.length;
      if (r.chance((0.12 + (q - 10) * 0.015).clamp(0.03, 0.3))) {
        att.tackles++;
        _frame('counterpress');
        return;
      }
    }
    _switch(def, 1 - p);
    // Counter-attack opportunity.
    var counterChance = 0.0;
    if (dt.counter) counterChance += 0.2;
    counterChance += 0.06 * (at.mentality - 2);
    if (at.regroup) counterChance -= 0.08;
    if (highPress) counterChance += 0.15;
    if (p > 0.5 && r.chance(counterChance.clamp(0.0, 0.6))) {
      counterBonus = 3;
      progress = math.max(progress, highPress ? 0.72 : 0.45);
      _frame('counter');
      if (highPress && r.chance(0.6)) {
        _event('chance', def.idx, '${winner?.p.shortName ?? 'A defender'} wins it high up the pitch — danger!');
      }
    } else {
      _frame('turnover');
    }
    if (winner != null && r.chance(0.04 * ctx.refStrictness * (0.6 + dt.tackling * 0.4))) {
      // Clumsy challenge while winning the ball.
      _foul(def, att, winner, loser);
    }
  }

  // --------------------------------------------------------- results
  void _finalRatings() {
    for (final s in sides) {
      final other = sides[1 - s.idx];
      final res = s.goals > other.goals ? 0.25 : (s.goals == other.goals ? 0.0 : -0.25);
      for (final m in s.all) {
        if (m.minutesPlayed(displayMinute) <= 0 && !m.red) continue;
        m.rating += res;
        if (other.goals == 0 && m.pos.line <= 1 && m.minutesPlayed(displayMinute) >= 60) m.rating += 0.4;
        m.rating += r.gaussian(0, 0.15);
        m.rating = m.rating.clamp(3.0, 10.0);
      }
    }
  }

  MatchResult result() {
    final res = MatchResult();
    res.hg = home.goals;
    res.ag = away.goals;
    res.extraTime = extraTime;
    res.pensH = pensH;
    res.pensA = pensA;
    res.xgH = home.xg;
    res.xgA = away.xg;
    res.events = events;
    res.statsH = home.statLine(away);
    res.statsA = away.statLine(home);
    res.goals = goalLog;
    final end = displayMinute;
    var best = -1.0;
    for (final s in sides) {
      for (final m in s.all) {
        final mins = m.minutesPlayed(end).clamp(0, 130);
        res.lines.add(PlayerLine(m.p.id, s.idx, mins, m.goals, m.assists, m.shots,
            m.onTarget, m.passes, m.passOk, m.keyPasses, m.tackles,
            m.interceptions, m.saves, m.yellow, m.red, m.injured, m.minOn == 0,
            double.parse(m.rating.toStringAsFixed(1)), m.xg, m.xa));
        if (m.injured) res.injuredIds.add(m.p.id);
        if (m.rating > best && mins > 0) {
          best = m.rating;
          res.motm = m.p.id;
        }
      }
    }
    return res;
  }

  /// Current condition of on-pitch players (for UI).
  Map<int, double> conditions() => {
        for (final s in sides)
          for (final m in s.onPitch) m.p.id: m.cond
      };
}
