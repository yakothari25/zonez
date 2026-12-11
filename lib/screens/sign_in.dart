import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../theme.dart';
import '../widgets/common.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool _busy = false;

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw Exception('Google did not return an ID token');
      await db.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken);
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled && mounted) {
        toast(context, e.description ?? 'Google sign-in failed');
      }
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Spacer(),
              const _Rings(),
              const SizedBox(height: 28),
              const Text('Meet people who are here, right now.',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1)),
              const SizedBox(height: 12),
              const Muted('See who nearby is open to making a friend, share interests, and say hi in one tap. '
                  'You stay invisible until you choose otherwise.'),
              const Spacer(),
              FilledButton.icon(
                onPressed: _busy ? null : _google,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.login),
                label: const Text('Continue with Google'),
              ),
              const SizedBox(height: 10),
              const Center(child: Muted('Beta in Mumbai and Nagpur · 18+ only')),
            ]),
          ),
        ),
      );
}

class _Rings extends StatelessWidget {
  const _Rings();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 220,
        child: Stack(alignment: Alignment.center, children: [
          for (final (r, a) in [(220.0, .08), (150.0, .13), (80.0, .2)])
            Container(
              width: r,
              height: r,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: brand.withValues(alpha: a),
                border: Border.all(color: brand.withValues(alpha: .5)),
              ),
            ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(shape: BoxShape.circle, color: ink, border: Border.all(color: brand, width: 4)),
          ),
        ]),
      );
}
