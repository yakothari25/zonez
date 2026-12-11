import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'home.dart';

class FriendsTab extends StatefulWidget {
  const FriendsTab({super.key});
  @override
  State<FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends State<FriendsTab> {
  List<Person> _friends = [];
  bool _loaded = false;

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
      final f = await Api.friends();
      if (mounted) {
        setState(() {
          _friends = f;
          _loaded = true;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final on = _friends.where((f) => f.available).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        const Text('Friends', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        if (on.isNotEmpty)
          Card(
            color: const Color(0xFFFFF1EC),
            child: ListTile(
              title: Text('${on.length} friend${on.length > 1 ? 's' : ''} available now',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(on.map((f) => '${f.firstName} ${f.zoneLabel}').join(' · ')),
            ),
          ),
        SectionTitle('All friends · ${_friends.length}'),
        if (_loaded && _friends.isEmpty) const Muted('No friends yet. Accepted requests stay here until one of you unfriends.'),
        for (final f in _friends)
          Card(
            child: ListTile(
              leading: Avatar(id: f.id, name: f.firstName),
              title: Text(f.firstName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                f.available ? 'Available ${f.zoneLabel}' : (f.lastMessage ?? 'Say hi'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(friendId: f.id, name: f.firstName)))
                  .then((_) => _load()),
              trailing: FriendMenu(id: f.id, name: f.firstName, onDone: _load),
            ),
          ),
      ]),
    );
  }
}

/// Unfriend / block / report, used in the list and in chat.
class FriendMenu extends StatelessWidget {
  const FriendMenu({super.key, required this.id, required this.name, required this.onDone});
  final String id, name;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'More for $name',
        onSelected: (v) async {
          var ok = false;
          if (v == 'unfriend') {
            final sure = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text('Unfriend $name?'),
                content: const Text('You’ll both drop off each other’s lists.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unfriend')),
                ],
              ),
            );
            if (sure == true && context.mounted) {
              ok = await guarded(context, () => Api.unfriend(id));
              if (ok && context.mounted) toast(context, 'Unfriended $name');
            }
          } else if (v == 'block') {
            ok = await confirmBlock(context, id, name);
          } else if (v == 'report') {
            ok = await showReportSheet(context, id, name);
          }
          if (ok) {
            changes.value++;
            onDone();
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'unfriend', child: Text('Unfriend')),
          PopupMenuItem(value: 'block', child: Text('Block')),
          PopupMenuItem(value: 'report', child: Text('Report')),
        ],
      );
}
