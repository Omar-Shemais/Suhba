import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:geolocator/geolocator.dart';
import 'package:islamic_app/core/constants/api_constants.dart';

import '../models/masjed_model.dart';

enum MosqueFailureKind {
  servicesDisabled,
  permissionDenied,
  permissionBlocked,
  location,
  search,
}

class Failure {
  const Failure(this.message, this.kind);

  final String message;
  final MosqueFailureKind kind;
}

typedef MosqueResults = ({List<MasjedModel> mosques, bool fromGeoapify});

class NearestMsajedRepo {
  NearestMsajedRepo({Dio? dio}) : _dio = dio ?? _client;

  static const searchRadiusMeters = 5000;
  static const _searchFailure = Failure(
    'تعذّر تحميل المساجد القريبة. جرّب مرة أخرى.',
    MosqueFailureKind.search,
  );

  final Dio _dio;

  Future<Either<Failure, Position>> getUserCurrentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return left(
          const Failure(
            'فعّل خدمة الموقع عشان نقدر نحدد المساجد القريبة منك.',
            MosqueFailureKind.servicesDisabled,
          ),
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return left(
          const Failure(
            'اسمح لصحبة بالوصول لموقعك من إعدادات التطبيق.',
            MosqueFailureKind.permissionBlocked,
          ),
        );
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse &&
          permission != LocationPermission.unableToDetermine) {
        return left(
          const Failure(
            'اسمح بالوصول لموقعك عشان نعرض المساجد القريبة.',
            MosqueFailureKind.permissionDenied,
          ),
        );
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        final cached = await Geolocator.getLastKnownPosition();
        if (cached != null &&
            cached.accuracy <= 200 &&
            DateTime.now().difference(cached.timestamp).abs() <=
                const Duration(minutes: 2)) {
          position = cached;
        }
      }
      if (position != null &&
          _validCoordinates(position.latitude, position.longitude)) {
        return right(position);
      }
    } catch (_) {
      // Permission or location services can change during the request.
    }
    return left(
      const Failure(
        'تعذّر تحديد موقعك. تأكد إن خدمة الموقع شغّالة وحاول مرة أخرى.',
        MosqueFailureKind.location,
      ),
    );
  }

  Future<Either<Failure, MosqueResults>> getNearestMasjeds(
    Position position, {
    CancelToken? cancelToken,
  }) async {
    if (!_validCoordinates(position.latitude, position.longitude)) {
      return left(
        const Failure(
          'الموقع الحالي غير صالح للبحث.',
          MosqueFailureKind.location,
        ),
      );
    }

    final around =
        'around:$searchRadiusMeters,${position.latitude},${position.longitude}';
    final query =
        '''
[out:json][timeout:7];
(
  nwr["amenity"="place_of_worship"]["religion"="muslim"]($around);
  nwr["building"="mosque"]($around);
  nwr["amenity"="place_of_worship"][!"religion"]["name"~"مسجد|جامع|مصلى|mosque|masjid|musalla",i]($around);
  nwr["amenity"="place_of_worship"][!"religion"]["name:ar"~"مسجد|جامع|مصلى"]($around);
);
out center;
''';

    // Only try another provider when the first one fails. An actual empty
    // result is distinct from a timeout or an incomplete Overpass response.
    for (final endpoint in ApiConstants.overpassEndpoints) {
      if (cancelToken?.isCancelled == true) return left(_searchFailure);
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          endpoint,
          queryParameters: {'data': query},
          cancelToken: cancelToken,
        );
        final payload = response.data;
        final elements = payload?['elements'];
        if (payload?['remark'] != null || elements is! List) continue;

        final candidates = <MasjedModel>[];
        for (final element in elements.whereType<Map>()) {
          final tags = element['tags'];
          if (tags is! Map) continue;
          final center = element['center'];
          final lat = element['lat'] ?? (center is Map ? center['lat'] : null);
          final lng = element['lon'] ?? (center is Map ? center['lon'] : null);
          final id = element['id'];
          final type = element['type'];
          if (id is! int || type is! String || lat is! num || lng is! num) {
            continue;
          }
          final candidate = _candidate(
            position,
            id: '$type/$id',
            name: _text(tags['name:ar']) ?? _text(tags['name']),
            lat: lat.toDouble(),
            lng: lng.toDouble(),
            address: [
              _text(tags['addr:street']),
              _text(tags['addr:district']) ?? _text(tags['addr:suburb']),
            ].nonNulls.join('، '),
          );
          if (candidate != null) candidates.add(candidate);
        }
        return right((
          mosques: _nearestDistinct(candidates),
          fromGeoapify: false,
        ));
      } on Exception {
        continue;
      }
    }

    if (ApiConstants.geoapifyApiKey.isNotEmpty &&
        cancelToken?.isCancelled != true) {
      try {
        final coordinates = '${position.longitude},${position.latitude}';
        final response = await _dio.get<Map<String, dynamic>>(
          'https://api.geoapify.com/v2/places',
          queryParameters: {
            'categories': 'religion.place_of_worship.islam',
            'filter': 'circle:$coordinates,$searchRadiusMeters',
            'bias': 'proximity:$coordinates',
            'lang': 'ar',
            'limit': 60,
            'apiKey': ApiConstants.geoapifyApiKey,
          },
          cancelToken: cancelToken,
        );
        final features = response.data?['features'];
        if (features is List) {
          final candidates = <MasjedModel>[];
          for (final feature in features.whereType<Map>()) {
            final place = feature['properties'];
            if (place is! Map) continue;
            final lat = place['lat'];
            final lng = place['lon'];
            final id = _text(place['place_id']);
            if (id == null || lat is! num || lng is! num) continue;
            final candidate = _candidate(
              position,
              id: id,
              name: _text(place['name']),
              lat: lat.toDouble(),
              lng: lng.toDouble(),
              address: _text(place['address_line2']) ?? '',
            );
            if (candidate != null) candidates.add(candidate);
          }
          return right((
            mosques: _nearestDistinct(candidates),
            fromGeoapify: true,
          ));
        }
      } on Exception {
        return left(_searchFailure);
      }
    }
    return left(_searchFailure);
  }

  static MasjedModel? _candidate(
    Position origin, {
    required String id,
    required String? name,
    required double lat,
    required double lng,
    required String address,
  }) {
    if (!_validCoordinates(lat, lng)) return null;
    final distance = Geolocator.distanceBetween(
      origin.latitude,
      origin.longitude,
      lat,
      lng,
    );
    if (distance > searchRadiusMeters) return null;
    return MasjedModel(
      id: id,
      name: name ?? 'مسجد',
      lat: lat,
      lng: lng,
      vicinity: address,
      distanceMeters: distance,
    );
  }

  static List<MasjedModel> _nearestDistinct(List<MasjedModel> candidates) {
    candidates.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    final accepted = <MasjedModel>[];
    final seenIds = <String>{};
    final names = <String, List<MasjedModel>>{};
    for (final mosque in candidates) {
      if (!seenIds.add(mosque.id)) continue;
      // Match a named node to its nearby building outline. Distinct nodes
      // and unnamed mosques can legitimately be very close to each other.
      final name = mosque.name.trim().toLowerCase();
      if (name != 'مسجد') {
        final matches = names.putIfAbsent(name, () => []);
        final kind = mosque.id.split('/').first;
        if (matches.any(
          (other) =>
              (other.id.startsWith('node/') != (kind == 'node')) &&
              Geolocator.distanceBetween(
                    other.lat,
                    other.lng,
                    mosque.lat,
                    mosque.lng,
                  ) <=
                  35,
        )) {
          continue;
        }
        matches.add(mosque);
      }
      accepted.add(mosque);
      if (accepted.length == 40) break;
    }
    return accepted;
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static bool _validCoordinates(double lat, double lng) =>
      lat.isFinite && lng.isFinite && lat.abs() <= 90 && lng.abs() <= 180;

  static final _client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      headers: {
        'Accept': 'application/json',
        'User-Agent': 'Suhbah/1.0 (com.zbooma.suhbah)',
      },
    ),
  );
}
