import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

class Place {
  Place({required this.id, required this.name, required this.type, required this.lat, required this.lng});
  final String id, name, type;
  final double lat, lng;
}

/// Google Places API (New), Nearby Search. Results are cached per ~500 m
/// cell for 30 minutes to stay inside the free monthly quota.
class PlacesService {
  static final _cache = <String, (DateTime, List<Place>)>{};

  static bool get enabled => Config.placesApiKey.isNotEmpty;

  static const _types = [
    'cafe', 'coffee_shop', 'bar', 'pub', 'restaurant', 'shopping_mall', 'park', 'playground', 'book_store',
  ];

  static Future<List<Place>> nearby(double lat, double lng) async {
    if (!enabled) return [];
    final key = '${(lat * 200).round()}:${(lng * 200).round()}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.$1).inMinutes < 30) return hit.$2;

    final res = await http.post(
      Uri.parse('https://places.googleapis.com/v1/places:searchNearby'),
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': Config.placesApiKey,
        'X-Goog-FieldMask': 'places.id,places.displayName,places.location,places.primaryTypeDisplayName',
        if (Config.androidCertSha1.isNotEmpty) 'X-Android-Package': Config.androidPackage,
        if (Config.androidCertSha1.isNotEmpty) 'X-Android-Cert': Config.androidCertSha1,
      },
      body: jsonEncode({
        'includedTypes': _types,
        'maxResultCount': 20,
        'rankPreference': 'POPULARITY',
        'locationRestriction': {
          'circle': {
            'center': {'latitude': lat, 'longitude': lng},
            'radius': 1500.0,
          },
        },
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Could not load places (${res.statusCode})');
    }
    final list = [
      for (final p in (jsonDecode(res.body)['places'] as List? ?? const []))
        Place(
          id: p['id'] as String,
          name: (p['displayName']?['text'] as String?) ?? 'Place',
          type: (p['primaryTypeDisplayName']?['text'] as String?) ?? 'Place',
          lat: (p['location']['latitude'] as num).toDouble(),
          lng: (p['location']['longitude'] as num).toDouble(),
        ),
    ];
    _cache[key] = (DateTime.now(), list);
    return list;
  }
}
