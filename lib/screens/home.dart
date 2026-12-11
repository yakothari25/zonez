import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/location.dart';
import 'friends.dart';
import 'nearby.dart';
import 'requests.dart';
import 'you.dart';

/// Bumped whenever requests or friendships change, so tabs can refetch.
final changes = ValueNotifier<int>(0);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;
  int _incoming = 0;
  RealtimeChannel? _channel;
  Timer? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channel = db
        .channel('home-$myId')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'requests', callback: (_) => _bump())
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'friendships', callback: (_) => _bump())
        .subscribe();
    changes.addListener(_countIncoming);
    AppState.instance.addListener(_onState);
    _countIncoming();
    _onState();
  }

  void _bump() => changes.value++;

  Future<void> _countIncoming() async {
    try {
      final n = (await Api.incoming()).length;
      if (mounted) setState(() => _incoming = n);
    } catch (_) {}
  }

  /// While available, refresh our position every 3 minutes (foreground only).
  void _onState() {
    if (AppState.instance.available) {
      _position ??= Timer.periodic(const Duration(minutes: 3), (_) => _refreshPosition());
    } else {
      _position?.cancel();
      _position = null;
    }
    if (mounted) setState(() {});
  }

  Future<void> _refreshPosition() async {
    if (!AppState.instance.available) return;
    try {
      final pos = await LocationService.current();
      final still = await AppState.instance.updatePosition(pos.latitude, pos.longitude);
      if (!still && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You reached a private place, so you are invisible now.')),
        );
      }
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPosition();
      _bump();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _channel?.unsubscribe();
    _position?.cancel();
    changes.removeListener(_countIncoming);
    AppState.instance.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: IndexedStack(index: _tab, children: [
            NearbyTab(onOpenSafety: () => setState(() => _tab = 3)),
            const RequestsTab(),
            const FriendsTab(),
            const YouTab(),
          ]),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() => _tab = i);
            _bump();
          },
          destinations: [
            const NavigationDestination(icon: Icon(Icons.radar), label: 'Nearby'),
            NavigationDestination(
              icon: Badge(isLabelVisible: _incoming > 0, label: Text('$_incoming'), child: const Icon(Icons.inbox_outlined)),
              label: 'Requests',
            ),
            const NavigationDestination(icon: Icon(Icons.people_outline), label: 'Friends'),
            const NavigationDestination(icon: Icon(Icons.shield_outlined), label: 'You'),
          ],
        ),
      );
}
