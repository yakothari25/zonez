import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../data/constants.dart';
import '../theme.dart';

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}

/// Runs [action] and shows any error as a snackbar. Returns true on success.
Future<bool> guarded(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) toast(context, friendlyError(e));
    return false;
  }
}

Color hueFor(String id) {
  final h = id.codeUnits.fold<int>(0, (a, c) => (a * 31 + c) % 360);
  return HSLColor.fromAHSL(1, h.toDouble(), .62, .46).toColor();
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.id, required this.name, this.size = 46});
  final String id, name;
  final double size;
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: hueFor(id),
        child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * .42)),
      );
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) =>
      const Tooltip(message: 'Verified', child: Icon(Icons.verified, size: 16, color: Color(0xFF2B7BFF)));
}

class InterestChips extends StatelessWidget {
  const InterestChips({super.key, required this.interests, this.mine = const []});
  final List<String> interests, mine;
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final i in interests)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: mine.contains(i) ? brand.withValues(alpha: .14) : const Color(0xFFF2EEEA),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(i,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: mine.contains(i) ? FontWeight.w700 : FontWeight.w500,
                      color: mine.contains(i) ? const Color(0xFFB8371A) : ink)),
            ),
        ],
      );
}

List<String> sharedWith(Person p) {
  final mine = AppState.instance.me?.interests ?? const [];
  return p.interests.where(mine.contains).toList();
}

class PersonTile extends StatelessWidget {
  const PersonTile({super.key, required this.person, required this.onTap});
  final Person person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = person;
    final shared = sharedWith(p);
    final mine = AppState.instance.me?.interests ?? const [];
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Avatar(id: p.id, name: p.firstName),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text('${p.firstName}${p.age != null ? ', ${p.age}' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                  const SizedBox(width: 4),
                  if (p.verified) const VerifiedBadge(),
                  const Spacer(),
                  if (p.isFriend)
                    const _Tag('Friend')
                  else if (p.requested)
                    const _Tag('Requested')
                  else
                    const _Tag('Say hi', filled: true),
                ]),
                const SizedBox(height: 2),
                Text([p.intent, p.zoneLabel].where((s) => s.isNotEmpty).join(' · '),
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                const SizedBox(height: 8),
                InterestChips(interests: p.interests, mine: mine),
                if (shared.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('${shared.length} shared interest${shared.length > 1 ? 's' : ''}',
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.filled = false});
  final String text;
  final bool filled;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: filled ? brand : const Color(0xFFF2EEEA),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: filled ? Colors.white : ink)),
      );
}

/// Bottom sheet for someone in your zone: interests, a note, send request,
/// block, report. Bio and chat unlock after they accept.
Future<void> showPersonSheet(BuildContext context, Person p, {VoidCallback? onChanged, void Function()? onOpenChat}) {
  final note = TextEditingController();
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(id: p.id, name: p.firstName, size: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('${p.firstName}${p.age != null ? ', ${p.age}' : ''}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(width: 4),
                if (p.verified) const VerifiedBadge(),
              ]),
              Text([p.intent, p.zoneLabel].where((s) => s.isNotEmpty).join(' · '),
                  style: TextStyle(color: Colors.grey.shade700)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        InterestChips(interests: p.interests, mine: AppState.instance.me?.interests ?? const []),
        const SizedBox(height: 14),
        if (p.isFriend)
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              onOpenChat?.call();
            },
            child: const Text('Open chat'),
          )
        else if (p.requested)
          const FilledButton(onPressed: null, child: Text('Request sent'))
        else ...[
          Text('More about ${p.firstName}, chat and location sharing unlock if they accept.',
              style: TextStyle(color: Colors.grey.shade700)),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLength: 140,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Add a note (optional)', hintText: 'Hey, saw you like chess too…', border: OutlineInputBorder()),
          ),
          FilledButton(
            onPressed: () async {
              final ok = await guarded(ctx, () => Api.sendRequest(p.id, note.text.trim()));
              if (ok && ctx.mounted) {
                Navigator.pop(ctx);
                toast(context, 'Request sent to ${p.firstName}');
                onChanged?.call();
              }
            },
            child: const Text('Send request'),
          ),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await confirmBlock(context, p.id, p.firstName);
                onChanged?.call();
              },
              child: const Text('Block'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await showReportSheet(context, p.id, p.firstName);
                onChanged?.call();
              },
              child: const Text('Report'),
            ),
          ),
        ]),
      ]),
    ),
  );
}

Future<bool> confirmBlock(BuildContext context, String id, String name) async {
  final ok = await guarded(context, () => Api.block(id));
  if (ok && context.mounted) toast(context, '$name is blocked and can’t see you anywhere');
  return ok;
}

Future<bool> showReportSheet(BuildContext context, String id, String name) async {
  final reason = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Report $name', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Our team reviews reports quickly. $name won’t know who reported. They’ll also be blocked.',
              style: TextStyle(color: Colors.grey.shade700)),
        ),
        for (final r in reportReasons) ListTile(title: Text(r), onTap: () => Navigator.pop(ctx, r)),
      ]),
    ),
  );
  if (reason == null || !context.mounted) return false;
  final ok = await guarded(context, () => Api.report(id, reason));
  if (ok && context.mounted) toast(context, 'Reported. They are hidden from you.');
  return ok;
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      );
}

class Muted extends StatelessWidget {
  const Muted(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(color: Colors.grey.shade700));
}
