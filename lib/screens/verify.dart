import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../widgets/common.dart';

/// Manual selfie verification for the beta: the selfie goes to a private
/// bucket and an admin approves it in the Supabase dashboard.
class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});
  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  bool _busy = false;

  Future<void> _selfie() async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1080,
      imageQuality: 80,
    );
    if (shot == null || !mounted) return;
    setState(() => _busy = true);
    final bytes = await shot.readAsBytes();
    if (!mounted) return;
    final ok = await guarded(context, () => Api.uploadSelfie(bytes));
    if (ok && mounted) toast(context, 'Selfie sent. We usually review within a few hours.');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _refresh() async {
    setState(() => _busy = true);
    await guarded(context, AppState.instance.loadMe);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final status = AppState.instance.me?.verification ?? 'none';
    return Scaffold(
      appBar: AppBar(title: const Text('Get verified'), actions: [
        TextButton(onPressed: () => db.auth.signOut(), child: const Text('Sign out')),
      ]),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          const Muted('Step 2 of 2. Everyone on Zonez is a verified real person. Verification is free.'),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.face_retouching_natural, size: 32),
                  SizedBox(width: 12),
                  Text('Live selfie', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                ]),
                const SizedBox(height: 10),
                Text(switch (status) {
                  'pending' => 'Thanks! A person on our team is checking your selfie. Pull down to refresh.',
                  'rejected' => 'We couldn’t verify that selfie. Please take a clear, well-lit photo of your face, with nothing covering it.',
                  _ => 'Take a clear selfie in good light. Only our review team sees it, never other users.',
                }),
                const SizedBox(height: 16),
                if (status == 'pending')
                  OutlinedButton(onPressed: _busy ? null : _refresh, child: const Text('Check status'))
                else
                  FilledButton.icon(
                    onPressed: _busy ? null : _selfie,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(status == 'rejected' ? 'Retake selfie' : 'Take selfie'),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          const Muted('Phone and ID checks come after the beta.'),
        ]),
      ),
    );
  }
}
