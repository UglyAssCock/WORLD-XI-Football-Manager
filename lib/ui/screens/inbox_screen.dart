import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../engine/systems/careers.dart';
import '../../models/misc.dart';
import '../app.dart';
import '../widgets/common.dart';
import 'career_screen.dart';
import 'club_screen.dart';
import 'transfers_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  MsgCat? filter;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final msgs = g.inbox.where((m) => !m.archived && (filter == null || m.cat == filter)).toList();
    final cats = g.inbox.map((m) => m.cat).toSet().toList()..sort((a, b) => a.index.compareTo(b.index));
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), children: [
          Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: const Text('All'), selected: filter == null, onSelected: (_) => setState(() => filter = null))),
          for (final c in cats)
            Padding(padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(c.label), selected: filter == c, onSelected: (_) => setState(() => filter = c))),
        ]),
      ),
      Row(children: [
        const SizedBox(width: 12),
        Text('${msgs.where((m) => !m.read).length} unread'),
        const Spacer(),
        TextButton(onPressed: () {
          for (final m in msgs) {
            m.read = true;
          }
          app.refresh();
        }, child: const Text('Mark all read')),
      ]),
      Expanded(
        child: msgs.isEmpty
            ? const EmptyState(Icons.inbox_outlined, 'Your inbox is empty.')
            : ListView.builder(
                itemCount: msgs.length,
                itemBuilder: (c, i) {
                  final m = msgs[i];
                  return Dismissible(
                    key: ValueKey(m.id),
                    onDismissed: (_) {
                      m.archived = true;
                      app.refresh();
                    },
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: m.priority >= 2 ? Colors.red.shade100 : (m.priority == 1 ? Colors.orange.shade100 : null),
                        child: Icon(_icon(m.cat), size: 20),
                      ),
                      title: Text(m.title, style: TextStyle(fontWeight: m.read ? FontWeight.normal : FontWeight.w700)),
                      subtitle: Text('${m.cat.label} · ${GameDate.short(m.day)}', maxLines: 1),
                      trailing: m.action.isNotEmpty && !m.actionDone ? const Icon(Icons.touch_app, size: 18) : null,
                      onTap: () {
                        m.read = true;
                        app.refresh();
                        Navigator.push(context, MaterialPageRoute(builder: (_) => MessageScreen(messageId: m.id)));
                      },
                    ),
                  );
                },
              ),
      ),
    ]);
  }

  IconData _icon(MsgCat c) => const {
        MsgCat.board: Icons.business_center_outlined, MsgCat.player: Icons.person_outline,
        MsgCat.staff: Icons.badge_outlined, MsgCat.scouting: Icons.search, MsgCat.transfer: Icons.swap_horiz,
        MsgCat.injury: Icons.healing, MsgCat.media: Icons.mic_none, MsgCat.competition: Icons.emoji_events_outlined,
        MsgCat.match: Icons.sports_soccer, MsgCat.job: Icons.work_outline, MsgCat.contract: Icons.description_outlined,
        MsgCat.finance: Icons.account_balance_outlined, MsgCat.youth: Icons.child_care, MsgCat.general: Icons.mail_outline,
      }[c]!;
}

class MessageScreen extends StatelessWidget {
  final int messageId;
  const MessageScreen({super.key, required this.messageId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final s = app.sim!;
    final m = g.inbox.firstWhere((x) => x.id == messageId);
    final actions = <Widget>[];
    void done() {
      m.actionDone = true;
      app.refresh();
    }

    if (!m.actionDone) {
      switch (m.action) {
        case 'incoming':
          final o = g.offers.where((x) => x.id == m.ref).firstOrNull;
          if (o != null && o.status == 0) {
            actions.addAll([
              FilledButton(onPressed: () {
                s.market.acceptIncoming(o);
                done();
                toast(context, o.status == 4 ? 'Transfer completed.' : 'The transfer collapsed.');
              }, child: const Text('Accept offer')),
              OutlinedButton(onPressed: () {
                s.market.rejectIncoming(o);
                done();
              }, child: const Text('Reject')),
            ]);
          }
          break;
        case 'offer':
          final o = g.offers.where((x) => x.id == m.ref).firstOrNull;
          if (o != null && (o.status == 1 || o.status == 3)) {
            actions.add(FilledButton(onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => OfferScreen(offerId: o.id)));
            }, child: Text(o.status == 1 ? 'Discuss personal terms' : 'Respond to counter-offer')));
          }
          break;
        case 'joboffer':
          final national = m.ref < 0;
          final id = national ? -m.ref - 1 : m.ref;
          final open = g.records.containsKey('offer:${m.ref}');
          if (open) {
            actions.addAll([
              FilledButton(onPressed: () {
                if (!national && g.manager.clubId >= 0) s.careers.resign();
                s.careers.acceptJob(id, national: national);
                g.records.remove('offer:${m.ref}');
                done();
                Navigator.pop(context);
              }, child: const Text('Accept job')),
              OutlinedButton(onPressed: () {
                g.records.remove('offer:${m.ref}');
                done();
              }, child: const Text('Decline')),
            ]);
          }
          break;
        case 'press':
          final q = Careers.press[m.ref.clamp(0, Careers.press.length - 1)];
          actions.add(Text(q.question, style: const TextStyle(fontWeight: FontWeight.w700)));
          for (var i = 0; i < q.answers.length; i++) {
            actions.add(OutlinedButton(onPressed: () {
              s.careers.answerPress(m.ref, i);
              done();
              toast(context, 'Your answer has been reported by the media.');
            }, child: Text(q.answers[i])));
          }
          actions.add(TextButton(onPressed: done, child: const Text('Send the assistant instead')));
          break;
        case 'jobs':
          actions.add(FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JobCentreScreen())), child: const Text('Open Job Centre')));
          break;
        case 'youth':
          if (g.userClub != null) {
            actions.add(FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ClubScreen(clubId: g.manager.clubId, initialTab: 4))), child: const Text('View academy')));
          }
          break;
        case 'ntsquad':
          actions.add(FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NationalTeamScreen())), child: const Text('Select squad')));
          break;
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(m.cat.label), actions: [
        IconButton(icon: const Icon(Icons.archive_outlined), onPressed: () {
          m.archived = true;
          app.refresh();
          Navigator.pop(context);
        }),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(m.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(GameDate.formatLong(m.day), style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        const SizedBox(height: 16),
        Text(m.body, style: const TextStyle(fontSize: 16, height: 1.5)),
        const SizedBox(height: 24),
        for (final a in actions) Padding(padding: const EdgeInsets.only(bottom: 8), child: a),
      ]),
    );
  }
}
