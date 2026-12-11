import 'dart:async';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/location.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'friends.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.friendId, required this.name});
  final String friendId, name;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _msgs = [];
  Person? _card;
  Map<String, dynamic>? _mine, _theirs; // live location shares
  RealtimeChannel? _channel;
  Timer? _tick, _pushPos;
  bool _gone = false;

  String get fid => widget.friendId;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _channel = db
        .channel('chat-$myId-$fid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (c) {
            final m = c.newRecord;
            final pair = {m['sender'], m['recipient']};
            if (pair.contains(fid) && pair.contains(myId)) {
              setState(() => _msgs = [..._msgs.where((x) => x['id'] != m['id']), m]);
              _toBottom();
              if (m['kind'] == 'system') _loadShares();
            }
          },
        )
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'location_shares', callback: (_) => _loadShares())
        .onPostgresChanges(event: PostgresChangeEvent.delete, schema: 'public', table: 'friendships', callback: (_) => _checkStillFriends())
        .subscribe();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (_mine != null || _theirs != null)) setState(() {});
    });
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _tick?.cancel();
    _pushPos?.cancel();
    super.dispose();
  }

  Future<void> _loadAll() async {
    try {
      final r = await Future.wait([Api.messages(fid), Api.profileCard(fid).then((c) => c == null ? <Map<String, dynamic>>[] : [c.row])]);
      final card = r[1];
      if (!mounted) return;
      setState(() {
        _msgs = r[0];
        _card = card.isEmpty ? null : Person(card.first);
        _gone = card.isEmpty || !(_card?.isFriend ?? false);
      });
      _toBottom();
      _loadShares();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _checkStillFriends() async {
    final c = await Api.profileCard(fid);
    if (mounted) setState(() => _gone = c == null || !c.isFriend);
  }

  Future<void> _loadShares() async {
    try {
      final rows = await Api.shares(fid);
      if (!mounted) return;
      setState(() {
        _mine = rows.where((r) => r['sharer'] == myId).firstOrNull;
        _theirs = rows.where((r) => r['sharer'] == fid).firstOrNull;
      });
      if (_live(_mine)) {
        _pushPos ??= Timer.periodic(const Duration(seconds: 30), (_) async {
          if (!_live(_mine)) {
            _pushPos?.cancel();
            _pushPos = null;
            return;
          }
          try {
            final p = await LocationService.current();
            await Api.updateSharedLocation(p.latitude, p.longitude);
          } catch (_) {}
        });
      } else {
        _pushPos?.cancel();
        _pushPos = null;
      }
    } catch (_) {}
  }

  bool _live(Map<String, dynamic>? s) => s != null && DateTime.parse(s['expires_at'] as String).isAfter(DateTime.now());

  String _left(Map<String, dynamic> s) {
    final d = DateTime.parse(s['expires_at'] as String).difference(DateTime.now());
    return d.isNegative ? '0:00' : '${d.inMinutes}:${'${d.inSeconds % 60}'.padLeft(2, '0')}';
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    await guarded(context, () => Api.sendMessage(fid, text));
  }

  Future<void> _shareSheet() async {
    final minutes = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Share exact location', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Muted('${widget.name} sees your exact spot on a map until the timer ends or you stop. Only friends can ever see this.'),
            const SizedBox(height: 14),
            Row(children: [
              for (final m in [15, 30, 60]) ...[
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, m), child: Text('$m min'))),
                if (m != 60) const SizedBox(width: 8),
              ],
            ]),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _live(_theirs) ? null : () => Navigator.pop(ctx, 0),
              child: Text('Ask ${widget.name} for theirs'),
            ),
          ]),
        ),
      ),
    );
    if (minutes == null || !mounted) return;
    if (minutes == 0) {
      await guarded(context, () => Api.askLocation(fid));
      return;
    }
    await guarded(context, () async {
      final p = await LocationService.current();
      await Api.shareLocation(fid, p.latitude, p.longitude, minutes);
    });
    _loadShares();
  }

  String _system(Map<String, dynamic> m) {
    final body = m['body'] as String;
    if (body == 'now friends') return 'You are now friends. Say hi!';
    return '${m['sender'] == myId ? 'You' : widget.name} $body';
  }

  @override
  Widget build(BuildContext context) {
    final live = _live(_mine) || _live(_theirs);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          Avatar(id: fid, name: widget.name, size: 36),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Text(widget.name, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(width: 4), const VerifiedBadge()]),
            if (_card?.available ?? false)
              Text('Available ${_card!.zoneLabel}'.trim(), style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ]),
        ]),
        actions: [FriendMenu(id: fid, name: widget.name, onDone: () => Navigator.pop(context))],
      ),
      body: Column(children: [
        Expanded(
          child: ListView(controller: _scroll, padding: const EdgeInsets.all(14), children: [
            if (_card != null && _card!.isFriend) _unlockedCard(),
            if (live) _liveMap(),
            for (final m in _msgs)
              if (m['kind'] == 'system')
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Center(child: Text(_system(m), style: TextStyle(color: Colors.grey.shade600, fontSize: 13))),
                )
              else
                _bubble(m),
          ]),
        ),
        if (_gone)
          const SafeArea(child: Padding(padding: EdgeInsets.all(16), child: Muted('You’re no longer friends, so this chat is closed.')))
        else
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(children: [
                IconButton(onPressed: _shareSheet, icon: const Icon(Icons.location_on_outlined, color: brand), tooltip: 'Share location'),
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Message',
                      counterText: '',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                IconButton(onPressed: _send, icon: const Icon(Icons.send, color: brand), tooltip: 'Send'),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final me = m['sender'] == myId;
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
        decoration: BoxDecoration(
          color: me ? brand : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: me ? null : Border.all(color: const Color(0xFFEDE6E1)),
        ),
        child: Text(m['body'] as String, style: TextStyle(color: me ? Colors.white : ink)),
      ),
    );
  }

  Widget _unlockedCard() {
    final c = _card!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Unlocked now you’re friends', style: TextStyle(fontWeight: FontWeight.w700)),
          if (c.bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(c.bio)),
          if (c.job.isNotEmpty || c.languages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Muted([c.job, if (c.languages.isNotEmpty) 'Speaks ${c.languages}'].where((s) => s.isNotEmpty).join(' · ')),
            ),
          const SizedBox(height: 8),
          InterestChips(interests: c.interests, mine: AppState.instance.me?.interests ?? const []),
        ]),
      ),
    );
  }

  Widget _liveMap() {
    final pts = <(String, Map<String, dynamic>)>[
      if (_live(_mine)) ('You', _mine!),
      if (_live(_theirs)) (widget.name, _theirs!),
    ];
    final first = pts.first.$2;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        SizedBox(
          height: 180,
          child: GoogleMap(
            initialCameraPosition: CameraPosition(target: LatLng((first['lat'] as num).toDouble(), (first['lng'] as num).toDouble()), zoom: 17),
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            markers: {
              for (final (label, s) in pts)
                Marker(
                  markerId: MarkerId(label),
                  position: LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
                  infoWindow: InfoWindow(title: label),
                  icon: BitmapDescriptor.defaultMarkerWithHue(label == 'You' ? BitmapDescriptor.hueAzure : BitmapDescriptor.hueOrange),
                ),
            },
          ),
        ),
        if (_live(_mine))
          ListTile(
            dense: true,
            title: Text('You share your exact spot · ${_left(_mine!)} left'),
            trailing: TextButton(
              onPressed: () async {
                await guarded(context, () => Api.stopSharing(fid));
                _loadShares();
              },
              child: const Text('Stop'),
            ),
          ),
        if (_live(_theirs)) ListTile(dense: true, title: Text('${widget.name} shares their spot · ${_left(_theirs!)} left')),
      ]),
    );
  }
}
