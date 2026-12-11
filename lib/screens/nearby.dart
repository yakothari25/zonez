import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../data/constants.dart';
import '../data/location.dart';
import '../data/places.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'home.dart';

class NearbyTab extends StatefulWidget {
  const NearbyTab({super.key, required this.onOpenSafety});
  final VoidCallback onOpenSafety;
  @override
  State<NearbyTab> createState() => _NearbyTabState();
}

class _NearbyTabState extends State<NearbyTab> {
  final s = AppState.instance;
  Position? _pos;
  String? _posError;
  bool _placesMode = false;
  int _radius = 200;
  List<Place> _places = [];
  Map<String, int> _counts = {};
  String? _placesError;
  List<Person> _people = [];
  bool _busy = false;
  Timer? _poll, _tick;

  @override
  void initState() {
    super.initState();
    _placesMode = s.zone.isPlace;
    _radius = s.zone.radiusM;
    s.addListener(_onState);
    changes.addListener(_loadPeople);
    _locate();
    _onState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (s.available && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    changes.removeListener(_loadPeople);
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _onState() {
    if (s.available) {
      _poll ??= Timer.periodic(const Duration(seconds: 30), (_) => _loadPeople());
      _loadPeople();
    } else {
      _poll?.cancel();
      _poll = null;
      _people = [];
    }
    if (mounted) setState(() {});
  }

  Future<void> _locate() async {
    try {
      final p = await LocationService.current();
      if (!mounted) return;
      setState(() {
        _pos = p;
        _posError = null;
      });
      _loadPlaces();
    } catch (e) {
      if (mounted) setState(() => _posError = friendlyError(e));
    }
  }

  Future<void> _loadPlaces() async {
    if (_pos == null || !PlacesService.enabled) return;
    try {
      final list = await PlacesService.nearby(_pos!.latitude, _pos!.longitude);
      final counts = await Api.placeCounts([for (final p in list) p.id]);
      list.sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
      if (mounted) {
        setState(() {
          _places = list;
          _counts = counts;
          _placesError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _placesError = friendlyError(e));
    }
  }

  Future<void> _loadPeople() async {
    if (!s.available) return;
    try {
      final list = await Api.nearby();
      list.sort((a, b) => sharedWith(b).length.compareTo(sharedWith(a).length));
      if (mounted) setState(() => _people = list);
    } catch (_) {}
  }

  Future<void> _refresh() async {
    await _locate();
    await _loadPeople();
  }

  Future<void> _goAvailable() async {
    if (_pos == null) await _locate();
    if (_pos == null || !mounted) return;
    if (_placesMode && !s.zone.isPlace) return toast(context, 'Pick a place first');
    if (!_placesMode) s.zone = Zone.radius(_radius);
    setState(() => _busy = true);
    final ok = await guarded(context, () => s.goAvailable(_pos!.latitude, _pos!.longitude));
    if (mounted) {
      setState(() => _busy = false);
      if (ok) toast(context, 'You are visible ${_zoneLabel()}');
    }
  }

  Future<void> _setZone(Zone z) async {
    setState(() {
      if (!z.isPlace) _radius = z.radiusM;
    });
    if (s.available && _pos != null) {
      await guarded(context, () => s.changeZone(z, _pos!.latitude, _pos!.longitude));
      _loadPeople();
    } else {
      s.zone = z;
      setState(() {});
    }
  }

  String _zoneLabel() =>
      s.zone.isPlace && _placesMode ? 'at ${s.zone.placeName}' : 'within ${radiusLabel(_placesMode ? s.zone.radiusM : _radius)}';

  String _left() {
    final d = s.availableUntil!.difference(DateTime.now());
    if (d.isNegative) return '0:00';
    final h = d.inHours, m = d.inMinutes % 60, sec = d.inSeconds % 60;
    return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:${'$sec'.padLeft(2, '0')}' : '$m:${'$sec'.padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Row(children: [
          const Text('Nearby', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          const Spacer(),
          IconButton(onPressed: widget.onOpenSafety, icon: const Icon(Icons.shield_outlined), tooltip: 'Safety'),
        ]),
        if (_posError != null)
          Card(
            color: const Color(0xFFFFF3E0),
            child: ListTile(
              leading: const Icon(Icons.location_off_outlined),
              title: Text(_posError!),
              trailing: TextButton(onPressed: _locate, child: const Text('Retry')),
            ),
          ),
        _availabilityCard(),
        const SectionTitle('Zone'),
        _zonePicker(),
        SectionTitle(s.available ? '${_people.length} available ${_zoneLabel()}' : 'People here'),
        const Muted('Shared interests first. Zonez never shows how far away anyone is.'),
        const SizedBox(height: 8),
        ..._peopleList(),
      ]),
    );
  }

  Widget _availabilityCard() {
    if (s.available) {
      return Card(
        color: const Color(0xFFFFF1EC),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: brand)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.circle, color: Color(0xFF22C55E), size: 12),
              const SizedBox(width: 6),
              const Expanded(child: Text('You’re available', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
              Text(_left(), style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 2),
            Muted('Visible ${_zoneLabel()} · ${s.intent}'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                if (await guarded(context, s.goInvisible) && mounted) toast(context, 'You are invisible');
              },
              child: const Text('Go invisible'),
            ),
          ]),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('You’re invisible', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 4),
          const Muted('Go available to see who’s here. It’s two-way: you see people only while they can see you.'),
          const SizedBox(height: 12),
          const Muted('I’m up for'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final i in intents)
              ChoiceChip(label: Text(i), selected: s.intent == i, onSelected: (_) => setState(() => s.intent = i)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            const Expanded(child: Muted('Turn off after')),
            SegmentedButton<int>(
              segments: const [ButtonSegment(value: 60, label: Text('1 hr')), ButtonSegment(value: 120, label: Text('2 hr'))],
              selected: {s.durationMin},
              onSelectionChanged: (v) => setState(() => s.durationMin = v.first),
            ),
          ]),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _goAvailable, child: const Text('I’m available')),
        ]),
      ),
    );
  }

  Widget _zonePicker() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 200, child: _map())),
      const SizedBox(height: 10),
      if (PlacesService.enabled)
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Distance')), ButtonSegment(value: true, label: Text('Places'))],
          selected: {_placesMode},
          onSelectionChanged: (v) {
            setState(() => _placesMode = v.first);
            if (!v.first) _setZone(Zone.radius(_radius));
          },
        ),
      if (!_placesMode) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, children: [
          for (final r in radiusPresets)
            ChoiceChip(label: Text(radiusLabel(r)), selected: _radius == r, onSelected: (_) => _setZone(Zone.radius(r))),
        ]),
        const SizedBox(height: 4),
        Muted('Custom distance: ${radiusLabel(_radius)}'),
        Slider(
          min: 100,
          max: 2000,
          divisions: 38,
          value: _radius.toDouble(),
          label: radiusLabel(_radius),
          onChanged: (v) => setState(() => _radius = v.round()),
          onChangeEnd: (v) => _setZone(Zone.radius(v.round())),
        ),
      ] else ...[
        const SizedBox(height: 10),
        const Muted('Busiest zones near you first'),
        const SizedBox(height: 6),
        if (_placesError != null) Muted(_placesError!),
        if (_places.isEmpty && _placesError == null) const Muted('Looking for cafes, pubs, malls and parks near you…'),
        for (final p in _places)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: s.zone.placeId == p.id ? brand : const Color(0xFFEDE6E1), width: s.zone.placeId == p.id ? 2 : 1),
            ),
            child: ListTile(
              leading: Icon(_iconFor(p.type)),
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(p.type),
              trailing: Text('${_counts[p.id] ?? 0} here', style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () => _setZone(Zone.place(placeId: p.id, placeName: p.name, placeType: p.type, placeLat: p.lat, placeLng: p.lng)),
            ),
          ),
      ],
    ]);
  }

  IconData _iconFor(String type) {
    final t = type.toLowerCase();
    if (t.contains('cafe') || t.contains('coffee')) return Icons.local_cafe_outlined;
    if (t.contains('bar') || t.contains('pub')) return Icons.sports_bar_outlined;
    if (t.contains('restaurant')) return Icons.restaurant_outlined;
    if (t.contains('mall') || t.contains('store')) return Icons.shopping_bag_outlined;
    if (t.contains('park') || t.contains('playground')) return Icons.park_outlined;
    return Icons.place_outlined;
  }

  Widget _map() {
    if (_pos == null) {
      return Container(color: const Color(0xFFF2EEEA), child: const Center(child: Muted('Finding your location…')));
    }
    final me = LatLng(_pos!.latitude, _pos!.longitude);
    final zoom = _placesMode ? 14.5 : 16.2 - math.log(_radius / 200) / math.ln2;
    return GoogleMap(
      key: ValueKey('$_placesMode-$_radius-${s.zone.placeId}'),
      liteModeEnabled: true,
      initialCameraPosition: CameraPosition(target: me, zoom: zoom),
      myLocationEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      circles: {
        if (!_placesMode)
          Circle(
            circleId: const CircleId('zone'),
            center: me,
            radius: _radius.toDouble(),
            fillColor: brand.withValues(alpha: .14),
            strokeColor: brand,
            strokeWidth: 2,
          ),
      },
      markers: {
        Marker(markerId: const MarkerId('me'), position: me, icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)),
        if (_placesMode)
          for (final p in _places)
            Marker(
              markerId: MarkerId(p.id),
              position: LatLng(p.lat, p.lng),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                  s.zone.placeId == p.id ? BitmapDescriptor.hueOrange : BitmapDescriptor.hueRose),
              infoWindow: InfoWindow(title: p.name, snippet: '${_counts[p.id] ?? 0} available'),
            ),
      },
    );
  }

  List<Widget> _peopleList() {
    if (!s.available) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: const [
              Icon(Icons.visibility_off_outlined, size: 32),
              SizedBox(height: 8),
              Text('Go available to see who’s in your zone.', textAlign: TextAlign.center),
            ]),
          ),
        ),
      ];
    }
    if (_people.isEmpty) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text('Nobody available ${_zoneLabel()} yet', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Muted('Try a wider distance or one of the busiest places.'),
            ]),
          ),
        ),
      ];
    }
    return [
      for (final p in _people)
        PersonTile(
          person: p,
          onTap: () => showPersonSheet(
            context,
            p,
            onChanged: _loadPeople,
            onOpenChat: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(friendId: p.id, name: p.firstName))),
          ),
        ),
    ];
  }
}
