import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../app.dart';
import '../widgets/common.dart';

/// Sandbox-mode world editor for a single player.
class PlayerEditorScreen extends StatefulWidget {
  final Player p;
  const PlayerEditorScreen({super.key, required this.p});
  @override
  State<PlayerEditorScreen> createState() => _PlayerEditorScreenState();
}

class _PlayerEditorScreenState extends State<PlayerEditorScreen> {
  late final TextEditingController first = TextEditingController(text: widget.p.first);
  late final TextEditingController last = TextEditingController(text: widget.p.last);

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit player'), actions: [
        TextButton(
          onPressed: () {
            if (first.text.trim().isNotEmpty || last.text.trim().isNotEmpty) {
              p.first = first.text.trim();
              p.last = last.text.trim().isEmpty ? p.last : last.text.trim();
            }
            p.recalc();
            app.refresh();
            Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: first, decoration: const InputDecoration(labelText: 'First name')),
        TextField(controller: last, decoration: const InputDecoration(labelText: 'Last name')),
        const SizedBox(height: 12),
        _stepper('Potential ability', p.pa, 1, 200, (v) => p.pa = v),
        _stepper('Morale', p.morale.round(), 0, 100, (v) => p.morale = v.toDouble()),
        const Divider(),
        for (var i = 0; i < A.count; i++) _stepper(A.names[i], p.attrs[i], 1, 20, (v) => p.attrs[i] = v),
      ]),
    );
  }

  Widget _stepper(String label, int value, int lo, int hi, void Function(int) set) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(onPressed: value > lo ? () => setState(() => set(value - 1)) : null, icon: const Icon(Icons.remove)),
        SizedBox(width: 36, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
        IconButton(onPressed: value < hi ? () => setState(() => set(value + 1)) : null, icon: const Icon(Icons.add)),
      ]);
}

/// Sandbox-mode world editor for a club.
class ClubEditorScreen extends StatefulWidget {
  final Club c;
  const ClubEditorScreen({super.key, required this.c});
  @override
  State<ClubEditorScreen> createState() => _ClubEditorScreenState();
}

class _ClubEditorScreenState extends State<ClubEditorScreen> {
  late final TextEditingController name = TextEditingController(text: widget.c.name);
  late final TextEditingController stadium = TextEditingController(text: widget.c.stadiumName);

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final app = AppScope.of(context);
    Widget money5(String label, int v, void Function(int) set) => Row(children: [
          Expanded(child: Text('$label: ${money(v)}')),
          IconButton(onPressed: () => setState(() => set(v - 5000000)), icon: const Icon(Icons.remove)),
          IconButton(onPressed: () => setState(() => set(v + 5000000)), icon: const Icon(Icons.add)),
        ]);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit club'), actions: [
        TextButton(
          onPressed: () {
            if (name.text.trim().isNotEmpty) c.name = name.text.trim();
            if (stadium.text.trim().isNotEmpty) c.stadiumName = stadium.text.trim();
            app.refresh();
            Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
        TextField(controller: stadium, decoration: const InputDecoration(labelText: 'Stadium')),
        const SizedBox(height: 12),
        money5('Balance', c.balance, (v) => c.balance = v),
        money5('Transfer budget', c.transferBudget, (v) => c.transferBudget = v < 0 ? 0 : v),
        Row(children: [
          Expanded(child: Text('Reputation: ${c.reputation.round()}')),
          Expanded(flex: 2, child: Slider(value: c.reputation.clamp(1, 100), min: 1, max: 100, onChanged: (v) => setState(() => c.reputation = v))),
        ]),
        const SizedBox(height: 8),
        const Text('Colours'),
        Wrap(spacing: 8, children: [
          for (final col in const [0xFFC62828, 0xFF1565C0, 0xFF2E7D32, 0xFFF9A825, 0xFF000000, 0xFFFFFFFF, 0xFF6A1B9A, 0xFFEF6C00, 0xFF00838F, 0xFF8D6E63])
            GestureDetector(
              onTap: () => setState(() => c.color1 = col),
              child: CircleAvatar(backgroundColor: Color(col), radius: 16,
                  child: c.color1 == col ? const Icon(Icons.check, size: 16, color: Colors.grey) : null),
            ),
        ]),
        const SizedBox(height: 16),
        Center(child: Crest.club(c, size: 72)),
      ]),
    );
  }
}
