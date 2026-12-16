import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../data/world_pack.dart';
import '../engine/world/game_state.dart';
import '../engine/world/world_generator.dart';
import '../engine/world/world_sim.dart';
import '../models/competition.dart';
import '../models/misc.dart';
import '../persistence/save_codec.dart';
import '../persistence/save_store.dart';

/// Why the "Continue" loop stopped.
enum StopReason { userMatch, message, limit, seasonEvent, none }

/// Accent colours offered in settings.
const accentColors = <Color>[
  Color(0xFF1B8A5A), // pitch green
  Color(0xFF1565C0), // royal blue
  Color(0xFFC62828), // crimson
  Color(0xFF6A1B9A), // purple
  Color(0xFFEF6C00), // orange
  Color(0xFF00838F), // teal
  Color(0xFFB8860B), // gold
  Color(0xFF37474F), // slate
];
const accentNames = ['Pitch Green', 'Royal Blue', 'Crimson', 'Purple', 'Orange', 'Teal', 'Gold', 'Slate'];

/// Global app state: preferences, save slots and the running career.
class AppController extends ChangeNotifier {
  SharedPreferences? prefs;
  ThemeMode themeMode = ThemeMode.system;
  int accent = 0;
  bool tutorialSeen = false;
  int matchSpeed = 1; // 0 slow, 1 normal, 2 fast, 3 very fast
  int defaultView = 2; // 0 instant, 1 text, 2 tactical, 3 2D
  String? lastSlot;

  SaveStore? store;
  GameState? game;
  WorldSim? sim;
  String? slot;
  int lastSaveDay = 0;
  bool busy = false;
  String busyText = '';
  double? busyProgress;
  WorldPack? _pack;
  String? packOverride; // JSON database pack applied on top of the built-in data

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    final pr = prefs!;
    themeMode = ThemeMode.values[pr.getInt('themeMode') ?? 0];
    accent = pr.getInt('accent') ?? 0;
    tutorialSeen = pr.getBool('tutorialSeen') ?? false;
    matchSpeed = pr.getInt('matchSpeed') ?? 1;
    defaultView = pr.getInt('defaultView') ?? 2;
    lastSlot = pr.getString('lastSlot');
    packOverride = pr.getString('packOverride');
    final dir = await getDatabasesPath();
    store = SaveStore(databaseFactory, p.join(dir, 'worldxi_saves.db'));
  }

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    prefs?.setInt('themeMode', m.index);
    notifyListeners();
  }

  void setAccent(int i) {
    accent = i;
    prefs?.setInt('accent', i);
    notifyListeners();
  }

  void setTutorialSeen(bool v) {
    tutorialSeen = v;
    prefs?.setBool('tutorialSeen', v);
    notifyListeners();
  }

  void setMatchSpeed(int v) {
    matchSpeed = v;
    prefs?.setInt('matchSpeed', v);
    notifyListeners();
  }

  void setDefaultView(int v) {
    defaultView = v;
    prefs?.setInt('defaultView', v);
    notifyListeners();
  }

  void setPackOverride(String? json) {
    packOverride = json;
    _pack = null;
    if (json == null) {
      prefs?.remove('packOverride');
    } else {
      prefs?.setString('packOverride', json);
    }
    notifyListeners();
  }

  void refresh() => notifyListeners();

  // ------------------------------------------------------------ database
  Future<WorldPack> loadPack() async {
    if (_pack != null) return _pack!;
    final pack = await WorldPack.loadBuiltIn((path) => rootBundle.loadString(path));
    if (packOverride != null) {
      pack.applyJsonPack(packOverride!);
    }
    _pack = pack;
    return pack;
  }

  // ------------------------------------------------------------ new game
  /// Generates a world in a background isolate and simulates it up to the
  /// career start date. The world is returned for job selection.
  Future<GameState> generateWorld(NewGameOptions opt) async {
    _setBusy(true, 'Building the football world…', 0);
    final pack = await loadPack();
    final port = ReceivePort();
    final sub = port.listen((m) {
      if (m is List && m.length == 2) {
        busyText = m[0] as String;
        busyProgress = (m[1] as num).toDouble();
        notifyListeners();
      }
    });
    try {
      return await _build(pack, opt, port.sendPort);
    } finally {
      await sub.cancel();
      port.close();
      _setBusy(false);
    }
  }

  /// Installs a generated world as the running career and saves it.
  Future<void> beginCareer(GameState g, String saveName, void Function(WorldSim s) setup) async {
    final s = WorldSim(g);
    g.saveName = saveName;
    setup(s);
    g.tutorialDone = true;
    game = g;
    sim = s;
    slot = 'slot_${DateTime.now().millisecondsSinceEpoch}';
    lastSaveDay = g.day;
    notifyListeners();
    await save();
  }

  void _setBusy(bool b, [String text = '', double? progress]) {
    busy = b;
    busyText = text;
    busyProgress = progress;
    notifyListeners();
  }

  // ------------------------------------------------------------ save / load
  Future<void> save({String? asSlot}) async {
    final g = game;
    if (g == null || store == null) return;
    final target = asSlot ?? slot ?? 'slot_${DateTime.now().millisecondsSinceEpoch}';
    _setBusy(true, 'Saving…');
    try {
      final Uint8List bytes = await _encode(g);
      await store!.write(target, bytes, SaveCodec.metaFor(g, target, size: bytes.length));
      slot = target;
      lastSaveDay = g.day;
      lastSlot = target;
      prefs?.setString('lastSlot', target);
    } finally {
      _setBusy(false);
    }
  }

  /// Loads a slot. Returns a note when the backup copy had to be used.
  Future<String?> load(String target) async {
    _setBusy(true, 'Loading career…');
    try {
      final (bytes, usedBackup) = await store!.readVerified(target, (b) {
        try {
          return b.length > 8;
        } catch (_) {
          return false;
        }
      });
      GameState g;
      var note = usedBackup ? 'The main save was damaged; the backup copy was restored.' : null;
      try {
        g = await _decode(bytes);
      } on SaveFormatException {
        if (usedBackup) rethrow;
        final bak = await store!.readBytes('$target${SaveStore.backupSuffix}');
        if (bak == null) rethrow;
        g = await _decode(bak);
        note = 'The main save was damaged; the backup copy was restored.';
      }
      game = g;
      sim = WorldSim(g);
      slot = target.endsWith(SaveStore.backupSuffix) ? target.substring(0, target.length - SaveStore.backupSuffix.length) : target;
      lastSaveDay = g.day;
      lastSlot = slot;
      prefs?.setString('lastSlot', slot!);
      return note;
    } finally {
      _setBusy(false);
    }
  }

  void closeGame() {
    game = null;
    sim = null;
    slot = null;
    notifyListeners();
  }

  // ------------------------------------------------------------ time
  /// Advances day by day until something needs the manager's attention.
  Future<StopReason> continueGame({int maxDays = 31}) async {
    final g = game, s = sim;
    if (g == null || s == null) return StopReason.none;
    if (s.userFixtureToday() != null) return StopReason.userMatch;
    _setBusy(true, 'Processing…');
    var reason = StopReason.limit;
    final startInbox = g.inbox.isEmpty ? -1 : g.inbox.first.id;
    try {
      for (var i = 0; i < maxDays; i++) {
        s.advanceDay(userMatchesAuto: false);
        busyText = 'Processing ${_dateText(g.day)}';
        notifyListeners();
        await Future<void>.delayed(Duration.zero);
        if (s.userFixtureToday() != null) {
          reason = StopReason.userMatch;
          break;
        }
        final important = g.inbox.takeWhile((m) => m.id != startInbox).any((m) => m.priority >= 1 && !m.read);
        if (important) {
          reason = StopReason.message;
          break;
        }
      }
    } finally {
      _setBusy(false);
    }
    if (g.settings.autosave && g.day - lastSaveDay >= g.settings.autosaveDays) {
      await save();
    }
    return reason;
  }

  String _dateText(int day) {
    final d = DateTime.utc(2000, 1, 1).add(Duration(days: day));
    return '${d.day}/${d.month}/${d.year}';
  }

  /// Plays the user's match today using an already computed result.
  void finishUserMatch(Fixture f, dynamic result, dynamic home, dynamic away) {
    sim!.applyResult(f, result, home, away);
    notifyListeners();
  }

  bool get hasGame => game != null;

  // Isolate entry points are static so that closures capture only their arguments.
  static Future<GameState> _build(WorldPack pack, NewGameOptions opt, SendPort send) => Isolate.run(() {
        send.send(['Generating nations, clubs and players…', 0.05]);
        final g = WorldGenerator(pack, opt).generate();
        final sim = WorldSim(g);
        sim.initNewWorld();
        send.send(['Simulating the first half of 2026…', 0.15]);
        sim.simulateUntil(WorldGenerator.careerStart, progress: (f) {
          send.send(['Simulating the first half of 2026…', 0.15 + f * 0.8]);
        });
        return g;
      });

  static Future<Uint8List> _encode(GameState g) => Isolate.run(() => SaveCodec.encode(g));

  static Future<GameState> _decode(Uint8List bytes) => Isolate.run(() => SaveCodec.decode(bytes));

  GameMode get mode => game?.settings.mode ?? GameMode.career;
}
