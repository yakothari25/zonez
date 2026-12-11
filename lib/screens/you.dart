import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/location.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';
import 'onboarding.dart';

class YouTab extends StatefulWidget {
  const YouTab({super.key});
  @override
  State<YouTab> createState() => _YouTabState();
}

class _YouTabState extends State<YouTab> {
  final s = AppState.instance;
  Set<String> _private = {};
  List<Person> _blocked = [];

  @override
  void initState() {
    super.initState();
    s.addListener(_rebuild);
    changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    s.removeListener(_rebuild);
    changes.removeListener(_load);
    super.dispose();
  }

  void _rebuild() => mounted ? setState(() {}) : null;

  Future<void> _load() async {
    try {
      final places = await Api.privatePlaces();
      final blocked = await Api.blocked();
      if (mounted) {
        setState(() {
          _private = {for (final p in places) p['label'] as String};
          _blocked = blocked;
        });
      }
    } catch (_) {}
  }

  Future<void> _setPrivate(String label, bool on) async {
    final ok = await guarded(context, () async {
      if (on) {
        final p = await LocationService.current();
        await Api.setPrivatePlace(label, p.latitude, p.longitude);
      } else {
        await Api.clearPrivatePlace(label);
      }
    });
    if (ok && mounted && on) toast(context, 'Saved. You go invisible automatically within 300 m of here.');
    _load();
  }

  Future<String> _locationLink() async {
    final p = await LocationService.current();
    return 'https://maps.google.com/?q=${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';
  }

  Future<void> _textTrusted(String message) async {
    final me = s.me!;
    if (me.trustedPhone.isEmpty) return toast(context, 'Add a trusted contact first');
    final uri = Uri(scheme: 'sms', path: me.trustedPhone, queryParameters: {'body': message});
    if (!await launchUrl(uri) && mounted) toast(context, 'Could not open your SMS app');
  }

  Future<void> _shareMeetup() async {
    await guarded(context, () async {
      final link = await _locationLink();
      await _textTrusted('Zonez: I’m meeting someone new from Zonez. I’m here: $link');
    });
  }

  Future<void> _editTrusted() async {
    final me = s.me!;
    final name = TextEditingController(text: me.trustedName);
    final phone = TextEditingController(text: me.trustedPhone);
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Trusted contact'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone, e.g. +91 98…')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    if (save == true && mounted) {
      await guarded(context, () => s.saveProfile({'trusted_name': name.text.trim(), 'trusted_phone': phone.text.trim()}));
    }
  }

  Future<void> _sos() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('SOS', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD92D20)),
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: '112')),
              icon: const Icon(Icons.call),
              label: const Text('Call 112'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => guarded(ctx, () async {
                final link = await _locationLink();
                await _textTrusted('SOS from Zonez. I need help. My location: $link');
              }),
              icon: const Icon(Icons.sms_outlined),
              label: Text(s.me!.trustedName.isEmpty ? 'Text my trusted contact' : 'Text ${s.me!.trustedName} my location'),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _deleteAccount() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text('Your profile, friends, chats and selfie are deleted for good. This can’t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD92D20)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure == true && mounted) await guarded(context, Api.deleteAccount);
  }

  Widget _switch(String title, String sub, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(sub), value: value, onChanged: onChanged);

  @override
  Widget build(BuildContext context) {
    final me = s.me;
    if (me == null) return const SizedBox();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
      const Text('You & safety', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(14),
          leading: CircleAvatar(
            radius: 28,
            backgroundColor: ink,
            child: Text(me.firstName[0].toUpperCase(), style: const TextStyle(color: brand, fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          title: Row(children: [
            Text(me.firstName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            if (me.verified) const VerifiedBadge(),
          ]),
          subtitle: Text('${me.city} · ${me.interests.join(', ')}'),
          trailing: IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit profile',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OnboardingScreen(editing: true))),
          ),
        ),
      ),
      const SectionTitle('Who can see me'),
      Card(
        child: Column(children: [
          _switch('Women only', 'Only women see you when you are available', me.womenOnly,
              (v) => guarded(context, () => s.saveProfile({'women_only': v}))),
          _switch('Verified people only', 'Hide from anyone not verified', me.verifiedOnly,
              (v) => guarded(context, () => s.saveProfile({'verified_only': v}))),
        ]),
      ),
      const SectionTitle('Private places'),
      Card(
        child: Column(children: [
          _switch('Home', _private.contains('home') ? 'You go invisible automatically here' : 'Turn on while you’re at home', _private.contains('home'),
              (v) => _setPrivate('home', v)),
          _switch('Work', _private.contains('work') ? 'You go invisible automatically here' : 'Turn on while you’re at work', _private.contains('work'),
              (v) => _setPrivate('work', v)),
        ]),
      ),
      const SectionTitle('Meetup safety'),
      Card(
        child: ListTile(
          title: const Text('Trusted contact', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(me.trustedName.isEmpty ? 'Add someone who gets your meetup details' : '${me.trustedName} · ${me.trustedPhone}'),
          onTap: _editTrusted,
          trailing: me.trustedPhone.isEmpty ? const Icon(Icons.add) : TextButton(onPressed: _shareMeetup, child: const Text('Share now')),
        ),
      ),
      const SectionTitle('Blocked'),
      if (_blocked.isEmpty) const Muted('Nobody blocked.'),
      for (final b in _blocked)
        Card(
          child: ListTile(
            leading: Avatar(id: b.id, name: b.firstName, size: 36),
            title: Text(b.firstName),
            trailing: TextButton(
              onPressed: () async {
                await guarded(context, () => Api.unblock(b.id));
                _load();
              },
              child: const Text('Unblock'),
            ),
          ),
        ),
      const SizedBox(height: 20),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD92D20)),
        onPressed: _sos,
        child: const Text('SOS'),
      ),
      const SizedBox(height: 20),
      OutlinedButton(
        onPressed: () async {
          if (s.available) await guarded(context, s.goInvisible);
          await db.auth.signOut();
        },
        child: const Text('Sign out'),
      ),
      TextButton(onPressed: _deleteAccount, child: const Text('Delete account', style: TextStyle(color: Color(0xFFD92D20)))),
    ]);
  }
}
