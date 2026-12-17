import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:islamic_app/features/nearest_mosque/data/models/masjed_model.dart';
import 'package:islamic_app/features/nearest_mosque/data/repositories/nearest_msajed_repo.dart';
import 'package:islamic_app/features/nearest_mosque/presentation/pages/nearest_masjed_screen.dart';

final _position = Position(
  longitude: 31.2357,
  latitude: 30.0444,
  timestamp: DateTime.utc(2026, 12, 17),
  accuracy: 10,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _ScreenRepository extends NearestMsajedRepo {
  _ScreenRepository({this.fail = false});

  final bool fail;

  @override
  Future<Either<Failure, Position>> getUserCurrentPosition() async =>
      right(_position);

  @override
  Future<Either<Failure, MosqueResults>> getNearestMasjeds(
    Position position, {
    CancelToken? cancelToken,
  }) async => fail
      ? left(
          const Failure(
            'تعذّر تحميل المساجد القريبة.',
            MosqueFailureKind.search,
          ),
        )
      : right((
          mosques: const [
            MasjedModel(
              id: 'node/1',
              name: 'مسجد الاختبار',
              lat: 30.047,
              lng: 31.236,
              vicinity: 'شارع الاختبار',
              distanceMeters: 295,
            ),
          ],
          fromGeoapify: false,
        ));
}

void main() {
  Dio fakeDio(Map<String, dynamic> Function(int) response) {
    final dio = Dio();
    var count = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: response(++count),
            ),
          );
        },
      ),
    );
    return dio;
  }

  test(
    'sorts by distance, prefers Arabic names, and merges only nearby duplicate representations',
    () async {
      Map<String, Object> node(int id, double offset, [String? name]) => {
        'type': 'node',
        'id': id,
        'lat': _position.latitude + offset,
        'lon': _position.longitude,
        'tags': {if (name != null) 'name:ar': name},
      };

      final repo = NearestMsajedRepo(
        dio: fakeDio((count) {
          expect(count, 1);
          return {
            'elements': [
              node(5, 0.06, 'خارج النطاق'),
              node(2, 0.00024, 'مسجد النور'),
              {
                'type': 'way',
                'id': 3,
                'center': {
                  'lat': _position.latitude + 0.00018,
                  'lon': _position.longitude,
                },
                'tags': {'name:ar': 'مسجد النور'},
              },
              node(1, 0.0001, 'مسجد النور'),
              node(4, 0.0003),
              node(6, 0.00031),
              {'type': 'node', 'id': 7, 'lat': 'bad'},
            ],
          };
        }),
      );
      final result = await repo.getNearestMasjeds(_position);
      final mosques = result
          .getOrElse(() => throw StateError('Search failed'))
          .mosques;
      expect(mosques.map((m) => m.id), [
        'node/1',
        'node/2',
        'node/4',
        'node/6',
      ]);
      expect(mosques.first.name, 'مسجد النور');
      expect(
        mosques.last.distanceMeters,
        greaterThan(mosques.first.distanceMeters),
      );
    },
  );

  test(
    'retries an incomplete API response, then accepts a valid empty result',
    () async {
      var hits = 0;
      final repo = NearestMsajedRepo(
        dio: fakeDio((count) {
          hits = count;
          return count == 1
              ? {'remark': 'timed out', 'elements': []}
              : {'elements': []};
        }),
      );
      final result = await repo.getNearestMasjeds(_position);
      expect(
        result.getOrElse(() => throw StateError('Search failed')).mosques,
        isEmpty,
      );
      expect(hits, 2);
    },
  );

  Future<void> openScreen(WidgetTester tester, {bool fail = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(
          home: NearestMasjedScreen(repository: _ScreenRepository(fail: fail)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  testWidgets(
    'fits nearby pins initially and exposes walking directions on selection',
    (tester) async {
      await openScreen(tester);
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.options.initialCameraFit, isA<FitCoordinates>());
      await tester.tap(find.text('مسجد الاختبار').last);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byTooltip('اتجاهات المشي إلى مسجد الاختبار'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keeps the map available when mosque lookup fails', (
    tester,
  ) async {
    await openScreen(tester, fail: true);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('تعذّر تحميل المساجد القريبة.'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
