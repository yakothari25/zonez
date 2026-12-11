import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/api.dart';
import 'screens/home.dart';
import 'screens/onboarding.dart';
import 'screens/sign_in.dart';
import 'screens/verify.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Config.isConfigured) {
    await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseKey);
    await GoogleSignIn.instance.initialize(serverClientId: Config.googleWebClientId);
  }
  runApp(const ZonezApp());
}

class ZonezApp extends StatelessWidget {
  const ZonezApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Zonez',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Config.isConfigured ? const AuthGate() : const _NotConfigured(),
      );
}

/// Signed out -> sign in. No profile -> onboarding. Not verified -> selfie.
/// Otherwise the app.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> _sub;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _sub = db.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedIn ||
          e.event == AuthChangeEvent.signedOut ||
          e.event == AuthChangeEvent.initialSession) {
        _load();
      }
    });
    AppState.instance.addListener(_onState);
  }

  void _onState() => setState(() {});

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (db.auth.currentSession == null) {
        AppState.instance.reset();
      } else {
        await AppState.instance.loadMe();
      }
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _sub.cancel();
    AppState.instance.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(friendlyError(_error!), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ]),
          ),
        ),
      );
    }
    if (db.auth.currentSession == null) return const SignInScreen();
    final me = AppState.instance.me;
    if (me == null) return const OnboardingScreen();
    if (!me.verified) return const VerifyScreen();
    return const HomeScreen();
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Zonez is not configured.\nRun with --dart-define-from-file=env.json (see SETUP.md).',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}
