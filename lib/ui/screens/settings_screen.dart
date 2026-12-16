import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/world_pack.dart';
import '../app.dart';
import '../app_controller.dart';
import '../widgets/common.dart';

const playStoreId = 'com.worldxi.world_xi';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _rateApp(BuildContext context) async {
    final market = Uri.parse('market://details?id=$playStoreId');
    final web = Uri.parse('https://play.google.com/store/apps/details?id=$playStoreId');
    try {
      if (await launchUrl(market, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    try {
      if (await launchUrl(web, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) toast(context, 'Could not open Google Play.');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        SectionCard(
          title: 'Appearance',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Theme'),
            RadioListTile<ThemeMode>(
              value: ThemeMode.system, groupValue: app.themeMode, onChanged: (v) => app.setThemeMode(v!),
              title: const Text('System Default (تلقائي حسب النظام)'), dense: true, contentPadding: EdgeInsets.zero),
            RadioListTile<ThemeMode>(
              value: ThemeMode.light, groupValue: app.themeMode, onChanged: (v) => app.setThemeMode(v!),
              title: const Text('Light (فاتح)'), dense: true, contentPadding: EdgeInsets.zero),
            RadioListTile<ThemeMode>(
              value: ThemeMode.dark, groupValue: app.themeMode, onChanged: (v) => app.setThemeMode(v!),
              title: const Text('Dark (داكن)'), dense: true, contentPadding: EdgeInsets.zero),
            const SizedBox(height: 8),
            const Text('Accent colour'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < accentColors.length; i++)
                Tooltip(
                  message: accentNames[i],
                  child: InkWell(
                    onTap: () => app.setAccent(i),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(
                        color: accentColors[i], shape: BoxShape.circle,
                        border: Border.all(width: 3, color: app.accent == i ? Theme.of(context).colorScheme.onSurface : Colors.transparent),
                      ),
                      child: app.accent == i ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
                    ),
                  ),
                ),
            ]),
          ]),
        ),
        SectionCard(
          title: 'Matches',
          child: Column(children: [
            _seg(context, 'Match speed', app.matchSpeed, const ['Slow', 'Normal', 'Fast', 'Very fast'], app.setMatchSpeed),
            const SizedBox(height: 12),
            _seg(context, 'Default match view', app.defaultView, const ['Result', 'Text', 'Tactical', '2D'], app.setDefaultView),
          ]),
        ),
        if (g != null)
          SectionCard(
            title: 'Simulation & saving',
            child: Column(children: [
              _seg(context, 'Simulation detail', g.settings.simDetail, const ['Fast', 'Balanced', 'Full'], (v) {
                g.settings.simDetail = v;
                app.refresh();
              }),
              const SizedBox(height: 4),
              const Text('Fast: only your matches in full detail. Balanced: your nation in detail. Full: every match at the detailed quick-sim level.',
                  style: TextStyle(fontSize: 12)),
              SwitchListTile(
                value: g.settings.autosave,
                onChanged: (v) {
                  g.settings.autosave = v;
                  app.refresh();
                },
                title: const Text('Autosave'),
                subtitle: Text('Every ${g.settings.autosaveDays} game days (a backup of the previous save is always kept)'),
                contentPadding: EdgeInsets.zero,
              ),
              Slider(
                value: g.settings.autosaveDays.toDouble(), min: 1, max: 30, divisions: 29,
                label: '${g.settings.autosaveDays} days',
                onChanged: g.settings.autosave ? (v) {
                  g.settings.autosaveDays = v.round();
                  app.refresh();
                } : null,
              ),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      await app.save();
                      if (context.mounted) toast(context, 'Game saved.');
                    },
                    icon: const Icon(Icons.save), label: const Text('Save now')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final name = await _ask(context, 'Save as new slot', '${g.saveName} (copy)');
                      if (name == null) return;
                      g.saveName = name;
                      await app.save(asSlot: 'slot_${DateTime.now().millisecondsSinceEpoch}');
                      if (context.mounted) toast(context, 'Saved as "$name".');
                    },
                    icon: const Icon(Icons.copy), label: const Text('Save as')),
                ),
              ]),
              const SizedBox(height: 8),
              KV('Difficulty', ['Easy', 'Normal', 'Hard', 'Realistic'][g.settings.difficulty]),
              KV('Game mode', g.settings.mode.name),
            ]),
          ),
        SectionCard(
          title: 'Database',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(app.packOverride == null
                ? 'Using the built-in World XI Open World database (generated clubs and players).'
                : 'A custom database pack is installed and will be used for new games.'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Import database pack (paste JSON)'),
              onPressed: () => _importPack(context, app),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.download),
              label: const Text('Copy current database pack to clipboard'),
              onPressed: () async {
                final pack = await app.loadPack();
                await Clipboard.setData(ClipboardData(text: pack.toJsonString()));
                if (context.mounted) toast(context, 'Database pack copied (${pack.nations.length} nations, ${pack.leagues.length} leagues).');
              },
            ),
            if (app.packOverride != null)
              TextButton(onPressed: () => app.setPackOverride(null), child: const Text('Remove custom pack')),
          ]),
        ),
        SectionCard(
          title: 'Help & about',
          child: Column(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: const Text('Replay tutorial'),
              onTap: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                app.setTutorialSeen(false);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.star_rate_rounded),
              title: const Text('تقييم التطبيق'),
              subtitle: const Text('Google Play'),
              onTap: () => _rateApp(context),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline),
              title: const Text('About & data licensing'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'World XI Football Manager',
                applicationVersion: '1.0.0',
                children: const [
                  Text('All clubs, players, staff and competitions are generated procedurally or described '
                      'generically. Nation names, confederations and city names are public geographic facts. '
                      'No real club crests, player photos, licensed names or proprietary statistics are included. '
                      'Past international tournament winners are public historical facts.\n\n'
                      'Real-world databases can be imported as JSON packs by the user, who is responsible for '
                      'having the rights to that data.'),
                ],
              ),
            ),
          ]),
        ),
        if (g != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('Save and return to main menu'),
              onPressed: () async {
                await app.save();
                app.closeGame();
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
            ),
          ),
      ]),
    );
  }

  Widget _seg(BuildContext context, String label, int value, List<String> items, void Function(int) set) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label),
      const SizedBox(height: 6),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [for (var i = 0; i < items.length; i++) ButtonSegment(value: i, label: Text(items[i], style: const TextStyle(fontSize: 12)))],
          selected: {value},
          onSelectionChanged: (s) => set(s.first),
        ),
      ),
    ]);
  }

  Future<String?> _ask(BuildContext context, String title, String initial) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _importPack(BuildContext context, AppController app) async {
    final ctl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Import database pack'),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: ctl, maxLines: 10,
            decoration: const InputDecoration(hintText: '{"format": "worldxi-pack", ...}'),
          ),
        ),
        actions: [
          TextButton(onPressed: () async {
            final d = await Clipboard.getData('text/plain');
            ctl.text = d?.text ?? '';
          }, child: const Text('Paste')),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Validate & import')),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    try {
      // Validate against a fresh copy of the built-in data first.
      app.setPackOverride(null);
      final base = await app.loadPack();
      final copy = WorldPack.fromJsonString(base.toJsonString());
      final problems = copy.applyJsonPack(text);
      if (problems.isNotEmpty) {
        if (context.mounted) {
          await showDialog(context: context, builder: (c) => AlertDialog(
            title: const Text('Pack rejected'),
            content: SingleChildScrollView(child: Text(problems.take(30).join('\n'))),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ));
        }
        return;
      }
      app.setPackOverride(text);
      if (context.mounted) toast(context, 'Database pack installed. It applies to new games.');
    } catch (e) {
      if (context.mounted) toast(context, 'Invalid pack: $e');
    }
  }
}
