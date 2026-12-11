import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get db => Supabase.instance.client;
String get myId => db.auth.currentUser!.id;

class Profile {
  Profile(this.row);
  final Map<String, dynamic> row;
  String get id => row['id'] as String;
  String get firstName => row['first_name'] as String;
  int get birthYear => row['birth_year'] as int;
  String get gender => row['gender'] as String;
  List<String> get interests => List<String>.from(row['interests'] as List);
  String get bio => row['bio'] as String? ?? '';
  String get job => row['job'] as String? ?? '';
  String get languages => row['languages'] as String? ?? '';
  String get city => row['city'] as String? ?? 'Mumbai';
  String get verification => row['verification'] as String;
  bool get verified => verification == 'verified';
  bool get womenOnly => row['women_only'] as bool;
  bool get verifiedOnly => row['verified_only'] as bool;
  String get trustedName => row['trusted_name'] as String? ?? '';
  String get trustedPhone => row['trusted_phone'] as String? ?? '';
}

/// Someone else, as the server chooses to show them. Never has a location.
class Person {
  Person(this.row);
  final Map<String, dynamic> row;
  String get id => (row['id'] ?? row['from_id'] ?? row['to_id']) as String;
  String get firstName => row['first_name'] as String;
  int? get age => row['age'] as int?;
  List<String> get interests => List<String>.from((row['interests'] as List?) ?? const []);
  String get intent => row['intent'] as String? ?? '';
  String get zoneLabel => row['zone_label'] as String? ?? '';
  bool get verified => row['verified'] as bool? ?? true;
  bool get isFriend => row['is_friend'] as bool? ?? false;
  String? get requestStatus => row['request_status'] as String?;
  bool get requested => requestStatus == 'pending' || requestStatus == 'ignored';
  String get bio => row['bio'] as String? ?? '';
  String get job => row['job'] as String? ?? '';
  String get languages => row['languages'] as String? ?? '';
  bool get available => row['available'] as bool? ?? false;
  String get note => row['note'] as String? ?? '';
  int? get requestId => row['id'] is int ? row['id'] as int : null;
  String? get lastMessage => row['last_message'] as String?;
}

class Zone {
  const Zone.radius(this.radiusM) : placeId = null, placeName = null, placeType = null, placeLat = null, placeLng = null;
  const Zone.place({required this.placeId, required this.placeName, required this.placeType, this.placeLat, this.placeLng})
      : radiusM = 200;
  final int radiusM;
  final String? placeId, placeName, placeType;
  final double? placeLat, placeLng;
  bool get isPlace => placeId != null;
}

/// App-wide state: my profile and whether I'm available.
class AppState extends ChangeNotifier {
  AppState._();
  static final instance = AppState._();

  Profile? me;
  DateTime? availableUntil;
  String intent = 'Coffee';
  int durationMin = 60;
  Zone zone = const Zone.radius(200);
  Timer? _expiry;

  bool get available => availableUntil != null && availableUntil!.isAfter(DateTime.now());

  Future<void> loadMe() async {
    final row = await db.from('profiles').select().eq('id', myId).maybeSingle();
    me = row == null ? null : Profile(row);
    final a = await db.from('availability').select().eq('user_id', myId).maybeSingle();
    if (a != null) {
      final until = DateTime.parse(a['until'] as String).toLocal();
      if (until.isAfter(DateTime.now())) {
        intent = a['intent'] as String;
        zone = a['zone_mode'] == 'place'
            ? Zone.place(placeId: a['place_id'], placeName: a['place_name'], placeType: a['place_type'])
            : Zone.radius(a['radius_m'] as int);
        _setUntil(until);
      }
    }
    notifyListeners();
  }

  Future<void> saveProfile(Map<String, dynamic> values) async {
    final row = await db.from('profiles').upsert({'id': myId, ...values}).select().single();
    me = Profile(row);
    notifyListeners();
  }

  Future<void> goAvailable(double lat, double lng) async {
    final until = await db.rpc('go_available', params: {
      'lat': lat,
      'lng': lng,
      'intent': intent,
      'minutes': durationMin,
      'zone_mode': zone.isPlace ? 'place' : 'radius',
      'radius_m': zone.radiusM,
      'place_id': zone.placeId,
      'place_name': zone.placeName,
      'place_type': zone.placeType,
    });
    _setUntil(DateTime.parse(until as String).toLocal());
    notifyListeners();
  }

  /// Change zone while already available (keeps the same end time).
  Future<void> changeZone(Zone z, double lat, double lng) async {
    zone = z;
    if (!available) return notifyListeners();
    final left = availableUntil!.difference(DateTime.now()).inMinutes;
    final keep = durationMin;
    durationMin = left.clamp(15, 180);
    try {
      await goAvailable(lat, lng);
    } finally {
      durationMin = keep;
    }
  }

  Future<void> goInvisible() async {
    await db.rpc('go_invisible');
    _expiry?.cancel();
    availableUntil = null;
    notifyListeners();
  }

  /// Returns false if the server made us invisible (private place).
  Future<bool> updatePosition(double lat, double lng) async {
    final ok = await db.rpc('update_position', params: {'lat': lat, 'lng': lng}) as bool;
    if (!ok) {
      availableUntil = null;
      notifyListeners();
    }
    return ok;
  }

  void _setUntil(DateTime until) {
    availableUntil = until;
    _expiry?.cancel();
    _expiry = Timer(until.difference(DateTime.now()), () {
      availableUntil = null;
      notifyListeners();
    });
  }

  void reset() {
    me = null;
    availableUntil = null;
    _expiry?.cancel();
  }
}

class Api {
  static Future<List<Person>> nearby() async =>
      [for (final r in await db.rpc('nearby_people') as List) Person(r as Map<String, dynamic>)];

  static Future<Person?> profileCard(String id) async {
    final rows = await db.rpc('profile_card', params: {'target': id}) as List;
    return rows.isEmpty ? null : Person(rows.first as Map<String, dynamic>);
  }

  static Future<Map<String, int>> placeCounts(List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await db.rpc('place_counts', params: {'place_ids': ids}) as List;
    return {for (final r in rows) r['place_id'] as String: r['available'] as int};
  }

  static Future<void> sendRequest(String id, String note) =>
      db.rpc('send_request', params: {'target': id, 'note': note});
  static Future<int> requestsLeft() async => await db.rpc('requests_left') as int;
  static Future<void> respond(int requestId, bool accept) =>
      db.rpc('respond_request', params: {'request_id': requestId, 'accept': accept});

  static Future<List<Person>> incoming() async =>
      [for (final r in await db.rpc('incoming_requests') as List) Person(r as Map<String, dynamic>)];
  static Future<List<Person>> sent() async =>
      [for (final r in await db.rpc('sent_requests') as List) Person(r as Map<String, dynamic>)];
  static Future<List<Person>> friends() async =>
      [for (final r in await db.rpc('my_friends') as List) Person(r as Map<String, dynamic>)];
  static Future<List<Person>> blocked() async =>
      [for (final r in await db.rpc('blocked_people') as List) Person(r as Map<String, dynamic>)];

  static Future<void> unfriend(String id) => db.rpc('unfriend', params: {'target': id});
  static Future<void> block(String id) => db.rpc('block_user', params: {'target': id});
  static Future<void> unblock(String id) => db.from('blocks').delete().eq('blocker', myId).eq('blocked', id);
  static Future<void> report(String id, String reason) =>
      db.rpc('report_user', params: {'target': id, 'reason': reason});

  static Future<List<Map<String, dynamic>>> messages(String friend) async {
    final rows = await db
        .from('messages')
        .select()
        .or('and(sender.eq.$myId,recipient.eq.$friend),and(sender.eq.$friend,recipient.eq.$myId)')
        .order('created_at')
        .limit(500);
    return rows;
  }

  static Future<void> sendMessage(String friend, String body) =>
      db.from('messages').insert({'sender': myId, 'recipient': friend, 'body': body});

  static Future<List<Map<String, dynamic>>> shares(String friend) => db
      .from('location_shares')
      .select()
      .or('and(sharer.eq.$myId,viewer.eq.$friend),and(sharer.eq.$friend,viewer.eq.$myId)');

  static Future<void> shareLocation(String friend, double lat, double lng, int minutes) => db.rpc(
      'share_location', params: {'friend': friend, 'lat': lat, 'lng': lng, 'minutes': minutes});
  static Future<void> updateSharedLocation(double lat, double lng) =>
      db.rpc('update_shared_location', params: {'lat': lat, 'lng': lng});
  static Future<void> stopSharing(String friend) => db.rpc('stop_sharing', params: {'friend': friend});
  static Future<void> askLocation(String friend) => db.rpc('ask_location', params: {'friend': friend});

  static Future<List<Map<String, dynamic>>> privatePlaces() => db.from('private_places').select('label');
  static Future<void> setPrivatePlace(String label, double lat, double lng) => db.from('private_places').upsert({
        'user_id': myId,
        'label': label,
        'geog': 'SRID=4326;POINT($lng $lat)',
      });
  static Future<void> clearPrivatePlace(String label) =>
      db.from('private_places').delete().eq('user_id', myId).eq('label', label);

  static Future<void> uploadSelfie(Uint8List bytes) async {
    final path = '$myId/selfie-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await db.storage.from('selfies').uploadBinary(path, bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
    await AppState.instance.saveProfile({'selfie_path': path, 'verification': 'pending'});
  }

  static Future<void> deleteAccount() async {
    final path = AppState.instance.me?.row['selfie_path'] as String?;
    if (path != null) {
      try {
        await db.storage.from('selfies').remove([path]);
      } catch (_) {}
    }
    await db.rpc('delete_my_account');
    await db.auth.signOut();
  }
}

/// Turns a Postgres/Supabase error into something a person can read.
String friendlyError(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  if (e is StorageException) return e.message;
  return e.toString().replaceFirst('Exception: ', '');
}
