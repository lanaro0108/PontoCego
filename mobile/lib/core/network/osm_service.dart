import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../data/models.dart';

class OsmSearchResult {
  const OsmSearchResult({
    required this.locations,
    required this.fromLiveApi,
    this.fallbackReason,
  });

  final List<Location> locations;
  final bool fromLiveApi;
  final String? fallbackReason;
}

class OsmPlaceService {
  OsmPlaceService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://nominatim.openstreetmap.org',
              connectTimeout: const Duration(seconds: 6),
              receiveTimeout: const Duration(seconds: 8),
            ),
          );

  final Dio _dio;
  final Map<String, List<Location>> _cache = {};
  DateTime? _lastRequestAt;

  Future<OsmSearchResult> search(
    String query, {
    List<Location> fallbackLocations = demoLocations,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < 3) {
      return OsmSearchResult(
        locations: _filterFallback(trimmed, fallbackLocations),
        fromLiveApi: false,
      );
    }

    final cacheKey = normalize(trimmed);
    if (_cache.containsKey(cacheKey)) {
      return OsmSearchResult(
        locations: _cache[cacheKey]!,
        fromLiveApi: true,
      );
    }

    try {
      final now = DateTime.now();
      if (_lastRequestAt != null) {
        final elapsed = now.difference(_lastRequestAt!);
        if (elapsed < const Duration(milliseconds: 1050)) {
          await Future<void>.delayed(
            const Duration(milliseconds: 1050) - elapsed,
          );
        }
      }
      _lastRequestAt = DateTime.now();

      final response = await _dio.get<List<dynamic>>(
        '/search',
        queryParameters: {
          'q': trimmed,
          'format': 'jsonv2',
          'addressdetails': 1,
          'countrycodes': 'br',
          'limit': 8,
        },
        options: Options(
          headers: {
            if (!kIsWeb)
              'User-Agent':
                  'PontoCego/1.0 (https://github.com/lanaro0108/PontoCego)',
            'Accept-Language': 'pt-BR',
          },
        ),
      );

      final items = response.data ?? const [];
      final parsed = items
          .whereType<Map<dynamic, dynamic>>()
          .map((raw) => _fromNominatim(Map<String, dynamic>.from(raw)))
          .toList();

      if (parsed.isNotEmpty) {
        _cache[cacheKey] = parsed;
        return OsmSearchResult(locations: parsed, fromLiveApi: true);
      }

      return OsmSearchResult(
        locations: _filterFallback(trimmed, fallbackLocations),
        fromLiveApi: true,
      );
    } catch (_) {
      return OsmSearchResult(
        locations: _filterFallback(trimmed, fallbackLocations),
        fromLiveApi: false,
        fallbackReason:
            'Consulta ao OpenStreetMap indisponível no momento; exibindo referências locais.',
      );
    }
  }

  List<Location> _filterFallback(String query, List<Location> source) {
    final needle = normalize(query);
    if (needle.isEmpty) return source;
    return source
        .where(
          (l) => normalize(
            '${l.block} ${l.room} ${l.city ?? ''} ${l.neighborhood ?? ''} ${l.osmDisplayName ?? ''}',
          ).contains(needle),
        )
        .toList();
  }

  Location _fromNominatim(Map<String, dynamic> row) {
    final address = row['address'] is Map
        ? Map<String, dynamic>.from(row['address'] as Map)
        : const <String, dynamic>{};
    final city =
        (address['city'] ??
                address['town'] ??
                address['municipality'] ??
                address['village'] ??
                address['state'] ??
                'Brasil')
            .toString();
    final neighborhood =
        (address['suburb'] ??
                address['neighbourhood'] ??
                address['quarter'] ??
                address['city_district'] ??
                'Região urbana')
            .toString();
    final displayName = (row['display_name'] ?? '').toString();
    final primaryName = (row['name'] ?? '').toString().trim().isNotEmpty
        ? row['name'].toString().trim()
        : displayName.split(',').first.trim();
    final osmType = (row['osm_type'] ?? 'node').toString();
    final osmId = (row['osm_id'] ?? row['place_id'] ?? '').toString();
    final placeKey = 'osm-$osmType-$osmId';

    return Location(
      placeKey,
      '$city · $neighborhood',
      '$primaryName (OpenStreetMap)',
      organizationId: demoOrganizationId,
      osmPlaceId: placeKey,
      osmDisplayName: displayName,
      city: city,
      neighborhood: neighborhood,
      latitude: double.tryParse((row['lat'] ?? '').toString()),
      longitude: double.tryParse((row['lon'] ?? '').toString()),
      source: 'osm',
    );
  }
}
