import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'home.dart';

class RequestsTab extends StatefulWidget {
  const RequestsTab({super.key});
  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  List<Person> _incoming = [], _sent = [];
  int _left = 10;

  @override
  void initState() {
    super.initState();
    changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Api.incoming(), Api.sent()]);
      final left = await Api.requestsLeft();
      if (mounted) {
        setState(() {
          _incoming = r[0];
          _sent = r[1];
          _left = left;
        });
      }
    } catch (_) {}
  }

  Future<void> _respond(Person p, bool accept) async {
    final ok = await guarded(context, () => Api.respond(p.requestId!, accept));
    if (!ok || !mounted) return;
    changes.value++;
    if (accept) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(friendId: p.id, name: p.firstName)));
    } else {
      toast(context, 'Ignored quietly');
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = AppState.instance.me?.interests ?? const <String>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        const Text('Requests', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Card(
          color: const Color(0xFFFFF8E6),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text('$_left of 10 requests left this hour. Limits stop anyone scanning a whole area.'),
          ),
        ),
        const SectionTitle('For you'),
        if (_incoming.isEmpty) const Muted('No requests right now. Go available so people nearby can find you.'),
        for (final p in _incoming)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(id: p.id, name: p.firstName),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p.firstName}, ${p.age}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Muted([p.intent, p.zoneLabel].where((s) => s.isNotEmpty).join(' · ')),
                    ]),
                  ),
                ]),
                if (p.note.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('“${p.note}”')),
                const SizedBox(height: 6),
                InterestChips(interests: p.interests, mine: mine),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => _respond(p, false), child: const Text('Ignore'))),
                  const SizedBox(width: 8),
                  Expanded(child: FilledButton(onPressed: () => _respond(p, true), child: const Text('Accept'))),
                ]),
                TextButton(onPressed: () => showReportSheet(context, p.id, p.firstName).then((_) => _load()), child: const Text('Report')),
              ]),
            ),
          ),
        if (_incoming.isNotEmpty) const Muted('Ignoring is silent. They are never told.'),
        const SectionTitle('Sent'),
        if (_sent.isEmpty) const Muted('Nothing waiting.'),
        for (final p in _sent)
          Card(
            child: ListTile(
              leading: Avatar(id: p.id, name: p.firstName, size: 40),
              title: Text(p.firstName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Waiting. If they don’t answer, it expires when you go invisible.'),
            ),
          ),
      ]),
    );
  }
}
