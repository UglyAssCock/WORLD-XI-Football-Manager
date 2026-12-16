import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../persistence/save_codec.dart';
import '../app.dart';
import '../widgets/common.dart';
import 'new_game_screen.dart';
import 'settings_screen.dart';

class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(colors: [cs.primary, cs.tertiary], begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.sports_soccer, size: 48, color: cs.onPrimary),
                const SizedBox(height: 12),
                Text('WORLD XI', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: cs.onPrimary, letterSpacing: 2)),
                Text('Football Manager', style: TextStyle(fontSize: 18, color: cs.onPrimary.withValues(alpha: 0.9))),
                const SizedBox(height: 8),
                Text('211 nations · league pyramids · continental & international football',
                    style: TextStyle(fontSize: 12, color: cs.onPrimary.withValues(alpha: 0.8))),
              ]),
            ),
            const SizedBox(height: 24),
            if (app.lastSlot != null)
              _BigButton(icon: Icons.play_arrow_rounded, label: 'Continue career', onTap: () async {
                try {
                  final note = await app.load(app.lastSlot!);
                  if (note != null && context.mounted) toast(context, note);
                } catch (e) {
                  if (context.mounted) toast(context, 'Could not load: $e');
                }
              }),
            _BigButton(icon: Icons.add_circle_outline, label: 'New game', onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const NewGameScreen()));
            }),
            _BigButton(icon: Icons.folder_open, label: 'Load game', onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const LoadScreen()));
            }),
            _BigButton(icon: Icons.settings_outlined, label: 'Settings', onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
            }),
            const SizedBox(height: 24),
            Text('All clubs, players and staff are generated. Real nation and city names only; no real club crests, photos or licensed data.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: cs.outline)),
          ],
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _BigButton({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class LoadScreen extends StatefulWidget {
  const LoadScreen({super.key});
  @override
  State<LoadScreen> createState() => _LoadScreenState();
}

class _LoadScreenState extends State<LoadScreen> {
  List<SaveMeta>? _saves;
  bool _showBackups = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final app = AppScope.read(context);
    final l = await app.store!.list(includeBackups: _showBackups);
    if (mounted) setState(() => _saves = l);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Load game'), actions: [
        IconButton(
          tooltip: 'Show backups',
          icon: Icon(_showBackups ? Icons.history_toggle_off : Icons.history),
          onPressed: () {
            setState(() => _showBackups = !_showBackups);
            _refresh();
          },
        ),
      ]),
      body: _saves == null
          ? const Center(child: CircularProgressIndicator())
          : _saves!.isEmpty
              ? const EmptyState(Icons.save_outlined, 'No saved careers yet.')
              : ListView(children: [
                  for (final s in _saves!)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.sports_soccer),
                        title: Text(s.name),
                        subtitle: Text('${s.managerName} · ${s.teamName}\n${GameDate.formatLong(s.day)} · ${s.mode} · '
                            '${(s.sizeBytes / 1048576).toStringAsFixed(1)} MB'),
                        isThreeLine: true,
                        onTap: () async {
                          final nav = Navigator.of(context);
                          try {
                            final note = await app.load(s.slot);
                            nav.popUntil((r) => r.isFirst);
                            if (note != null && context.mounted) toast(context, note);
                          } catch (e) {
                            if (context.mounted) toast(context, 'Could not load: $e');
                          }
                        },
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'delete') {
                              if (await confirm(context, 'Delete save?', 'Delete "${s.name}" and its backup? This cannot be undone.', ok: 'Delete')) {
                                await app.store!.delete(s.slot);
                                _refresh();
                              }
                            } else if (v == 'rename') {
                              final ctl = TextEditingController(text: s.name);
                              final name = await showDialog<String>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: const Text('Rename save'),
                                  content: TextField(controller: ctl, autofocus: true),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
                                    FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Save')),
                                  ],
                                ),
                              );
                              if (name != null && name.trim().isNotEmpty) {
                                await app.store!.rename(s.slot, name.trim());
                                _refresh();
                              }
                            }
                          },
                          itemBuilder: (c) => const [
                            PopupMenuItem(value: 'rename', child: Text('Rename')),
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ),
                    ),
                ]),
    );
  }
}
