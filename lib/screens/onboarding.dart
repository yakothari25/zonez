import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../data/constants.dart';
import '../widgets/common.dart';

/// Profile setup. Also used from the You tab to edit the profile.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.editing = false});
  final bool editing;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _year = TextEditingController();
  final _bio = TextEditingController();
  final _job = TextEditingController();
  final _langs = TextEditingController();
  String? _gender;
  String _city = cities.first;
  final _interests = <String>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final me = AppState.instance.me;
    if (me != null) {
      _name.text = me.firstName;
      _year.text = '${me.birthYear}';
      _bio.text = me.bio;
      _job.text = me.job;
      _langs.text = me.languages;
      _gender = me.gender;
      _city = me.city;
      _interests.addAll(me.interests);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_gender == null) return toast(context, 'Pick how you identify');
    if (_interests.length < 3) return toast(context, 'Pick 3 to 5 interests');
    setState(() => _busy = true);
    final ok = await guarded(
      context,
      () => AppState.instance.saveProfile({
        'first_name': _name.text.trim(),
        'birth_year': int.parse(_year.text.trim()),
        'gender': _gender,
        'city': _city,
        'interests': _interests,
        'bio': _bio.text.trim(),
        'job': _job.text.trim(),
        'languages': _langs.text.trim(),
      }),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && widget.editing) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final thisYear = DateTime.now().year;
    return Scaffold(
      appBar: AppBar(title: Text(widget.editing ? 'Edit profile' : 'About you')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (!widget.editing) const Muted('Step 1 of 2. Only your first name, age and interests show before someone accepts you.'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            maxLength: 20,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'First name', border: OutlineInputBorder()),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
          ),
          TextFormField(
            controller: _year,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Birth year', border: OutlineInputBorder()),
            validator: (v) {
              final y = int.tryParse((v ?? '').trim());
              if (y == null || y < 1920) return 'Enter a valid year';
              if (y > thisYear - 18) return 'Zonez is for adults 18 and over';
              return null;
            },
          ),
          const SizedBox(height: 16),
          const Text('I am', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            emptySelectionAllowed: true,
            segments: const [
              ButtonSegment(value: 'woman', label: Text('Woman')),
              ButtonSegment(value: 'man', label: Text('Man')),
              ButtonSegment(value: 'nonbinary', label: Text('Non-binary')),
            ],
            selected: {?_gender},
            onSelectionChanged: (s) => setState(() => _gender = s.isEmpty ? null : s.first),
          ),
          const SizedBox(height: 16),
          const Text('City', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: [for (final c in cities) ButtonSegment(value: c, label: Text(c))],
            selected: {_city},
            onSelectionChanged: (s) => setState(() => _city = s.first),
          ),
          const SizedBox(height: 20),
          Row(children: [
            const Expanded(child: Text('Pick 3 to 5 interests', style: TextStyle(fontWeight: FontWeight.w700))),
            Muted('${_interests.length} of 5'),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final i in allInterests)
              FilterChip(
                label: Text(i),
                selected: _interests.contains(i),
                onSelected: (on) => setState(() {
                  if (!on) {
                    _interests.remove(i);
                  } else if (_interests.length < 5) {
                    _interests.add(i);
                  } else {
                    toast(context, 'Pick up to 5 interests');
                  }
                }),
              ),
          ]),
          const SizedBox(height: 20),
          const Muted('Unlocked for friends only'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _bio,
            maxLength: 200,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Bio', hintText: 'Window table, blue tote bag, always carrying a chess set.', border: OutlineInputBorder()),
          ),
          TextFormField(
            controller: _job,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Work or study', border: OutlineInputBorder()),
          ),
          TextFormField(
            controller: _langs,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Languages', hintText: 'Hindi, Marathi, English', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(widget.editing ? 'Save' : 'Continue'),
          ),
        ]),
      ),
    );
  }
}
