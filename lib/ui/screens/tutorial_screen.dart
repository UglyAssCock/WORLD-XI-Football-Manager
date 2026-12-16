import 'package:material_ui/material_ui.dart';

/// First-launch tutorial. Can be skipped and replayed from Settings.
class TutorialScreen extends StatefulWidget {
  final VoidCallback onDone;
  const TutorialScreen({super.key, required this.onDone});
  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  final _pc = PageController();
  int _page = 0;

  static const _pages = [
    (Icons.public, 'A living football world',
        'Every one of the 211 football nations is simulated: league pyramids with promotion and relegation, domestic cups, continental club competitions and international tournaments. Clubs, players and staff are generated, so every world is unique.'),
    (Icons.person_outline, 'Your manager career',
        'Create your manager, pick a starting point - unemployed, a small club, a giant, a national team or a club you design - and build a reputation that opens new doors.'),
    (Icons.inbox_outlined, 'Inbox and Continue',
        'Your inbox brings board messages, offers, injuries, press conferences and job news. Tap Continue to advance time; the game stops when a match or an important decision needs you.'),
    (Icons.groups_outlined, 'Squad and tactics',
        'Choose formations, player roles and duties, team instructions and set pieces. Your choices interact with the opponent inside the match engine.'),
    (Icons.sports_soccer, 'Matchday',
        'Watch matches as text commentary, a live tactical feed or a 2D animated pitch - or skip to the result. Make substitutions, change tactics and give team talks.'),
    (Icons.swap_horiz, 'Transfers, contracts and finances',
        'Scout, negotiate fees, loans and contracts, manage your wage bill and keep the board and supporters happy. Develop your academy and facilities.'),
    (Icons.save_outlined, 'Saves are safe',
        'Your career autosaves with a backup copy, and damaged saves are repaired from the backup automatically. You can replay this tutorial from Settings at any time.'),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: widget.onDone, child: const Text('Skip')),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: _pages.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (c, i) {
                final (icon, title, body) = _pages[i];
                return Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
                      child: Icon(icon, size: 60, color: cs.onPrimaryContainer),
                    ),
                    const SizedBox(height: 32),
                    Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    Text(body, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5)),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _pages.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: i == _page ? 22 : 8,
                height: 8,
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: i == _page ? cs.primary : cs.outlineVariant, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (last) {
                    widget.onDone();
                  } else {
                    _pc.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                  }
                },
                child: Text(last ? 'Get started' : 'Next'),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
