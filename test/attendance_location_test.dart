import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:omjaycargo/helpers/app_constant.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/staff/models/clock_in_record.dart';
import 'package:omjaycargo/staff/models/employee.dart';
import 'package:omjaycargo/staff/models/hrms_profile.dart';
import 'package:omjaycargo/staff/models/location_history.dart';
import 'package:omjaycargo/staff/screens/attendance_location_map_screen.dart';
import 'package:omjaycargo/staff/screens/clock_in_screen.dart';
import 'package:omjaycargo/staff/screens/history_screen.dart';
import 'package:omjaycargo/staff/screens/home_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/background_location_service.dart';
import 'package:omjaycargo/staff/services/firestore_service.dart';
import 'package:omjaycargo/staff/services/hrms_profile_service.dart';
import 'package:omjaycargo/staff/services/image_utils.dart';
import 'package:omjaycargo/staff/services/location_service.dart';
import 'package:omjaycargo/staff/services/spoof_detector_service.dart';
import 'package:omjaycargo/staff/services/storage_service.dart';
import 'package:omjaycargo/staff/widgets/staff_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockDioAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeSpoofDetector implements SpoofDetector {
  @override
  bool get isInitialized => true;

  @override
  bool get isModelAvailable => true;

  @override
  String? get initError => null;

  @override
  String get modelAssetPath => 'assets/models/minifasnet.tflite';

  @override
  Future<void> init({String? modelAsset, int numThreads = 2}) async {}

  @override
  Future<double> scoreLiveFrame({
    required LiveFrame frame,
    required Rect faceBox,
  }) async =>
      0.99;

  @override
  Future<double> scoreImageBytes({
    required Uint8List imageBytes,
    required Rect faceBox,
  }) async =>
      0.99;

  @override
  Future<void> dispose() async {}
}

class _FakeBackgroundLocationService implements BackgroundLocationService {
  BackgroundTrackingStatus statusToReturn;
  int startCalls = 0;
  int stopCalls = 0;
  int syncCalls = 0;
  int checkCalls = 0;
  String? lastStartedEmployeeId;
  String? lastStartedDateKey;

  _FakeBackgroundLocationService(this.statusToReturn);

  @override
  Future<void> startTracking({
    required String employeeId,
    required String dateKey,
    double? initialLat,
    double? initialLng,
    String? initialAddress,
    DateTime? startedAt,
  }) async {
    startCalls++;
    lastStartedEmployeeId = employeeId;
    lastStartedDateKey = dateKey;
    statusToReturn = BackgroundTrackingStatus(
      isTracking: true,
      employeeId: employeeId,
      dateKey: dateKey,
      lastSentAt: statusToReturn.lastSentAt,
      lastSentLat: initialLat ?? statusToReturn.lastSentLat,
      lastSentLng: initialLng ?? statusToReturn.lastSentLng,
      lastSentAddress: initialAddress ?? statusToReturn.lastSentAddress,
      sentCount: statusToReturn.sentCount,
      pendingCount: statusToReturn.pendingCount,
      lastError: statusToReturn.lastError,
      serviceRunning: true,
    );
  }

  @override
  Future<void> stopTracking() async {
    stopCalls++;
    statusToReturn = BackgroundTrackingStatus.inactive();
  }

  @override
  Future<void> syncNow() async {
    syncCalls++;
  }

  @override
  Future<void> checkLocationIfNeeded() async {
    checkCalls++;
  }

  @override
  Future<BackgroundTrackingStatus> getStatus() async => statusToReturn;
}

ResponseBody _jsonResponse(
  Map<String, dynamic> payload, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

FirestoreService _createTestFirestoreService(
  Future<ResponseBody> Function(RequestOptions options) handler,
) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppUrl.baseURL,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );
  dio.httpClientAdapter = _MockDioAdapter(handler);
  return FirestoreService(
    apiClient: ApiClient(dio: dio),
    storage: StorageService(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Location models & distance triggers', () {
    test('ClockInRecord parses total_distance_km and apiDateKey', () {
      final rec = ClockInRecord.fromJson({
        'id': 1201,
        'employee_id': 47,
        'date': '2026-12-26T00:00:00.000000Z',
        'clock_in': '08:20',
        'clock_out': '19:15',
        'total_hours': '10.92',
        'total_distance_km': '14.75',
        'status': 'present',
      });

      expect(rec.totalDistanceKm, 14.75);
      expect(rec.formattedDistanceKm, '14.75 km');
      expect(rec.apiDateKey, '2026-12-26');
    });

    test('DailyLocationHistory sorts chronologically and falls back to Haversine KM', () {
      final history = DailyLocationHistory.fromJson({
        'status': true,
        'date': '2026-12-26',
        'total_distance_km': 0,
        'data': [
          {
            'id': 2,
            'employee_id': 47,
            'latitude': 22.3180,
            'longitude': 70.8150,
            'address': 'Kalawad Road, Rajkot',
            'recorded_at': '2026-12-26 10:30:00',
          },
          {
            'id': 1,
            'employee_id': 47,
            'latitude': 22.3039,
            'longitude': 70.8022,
            'address': 'Rajkot Office',
            'recorded_at': '2026-12-26 09:00:00',
          },
        ],
      });

      expect(history.date, '2026-12-26');
      expect(history.points.length, 2);
      // Sorted chronologically: 09:00 first, 10:30 second
      expect(history.points.first.address, 'Rajkot Office');
      expect(history.points.last.address, 'Kalawad Road, Rajkot');
      // ~2.04 km between Rajkot Office and Kalawad Road
      expect(history.effectiveTotalDistanceKm, greaterThan(1.5));
      expect(history.effectiveTotalDistanceKm, lessThan(3.0));
    });

    test('DailyLocationHistory prefers server total_distance_km when > 0', () {
      final history = DailyLocationHistory.fromJson({
        'status': true,
        'date': '2026-12-26',
        'total_distance_km': 8.4,
        'data': [
          {
            'latitude': 22.3039,
            'longitude': 70.8022,
            'address': 'Rajkot Office',
            'recorded_at': '2026-12-26 09:00:00',
          },
        ],
      });

      expect(history.effectiveTotalDistanceKm, 8.4);
      expect(history.formattedDistanceKm, '8.40 km');
    });

    test('shouldSendLocationUpdate enforces 200m distance OR 30min elapsed rule', () {
      final baseTime = DateTime(2026, 12, 26, 10, 0, 0);

      // No prior baseline -> send immediately
      expect(
        BackgroundLocationService.shouldSendLocationUpdate(
          lastLat: null,
          lastLng: null,
          lastSentAt: null,
          currentLat: 22.3039,
          currentLng: 70.8022,
          now: baseTime,
        ),
        isTrue,
      );

      // 50m moved, 5 min elapsed -> do NOT send
      expect(
        BackgroundLocationService.shouldSendLocationUpdate(
          lastLat: 22.3039,
          lastLng: 70.8022,
          lastSentAt: baseTime,
          currentLat: 22.3042,
          currentLng: 70.8025,
          now: baseTime.add(const Duration(minutes: 5)),
        ),
        isFalse,
      );

      // ~222m moved (~0.002 deg latitude), 2 min elapsed -> SEND
      expect(
        BackgroundLocationService.shouldSendLocationUpdate(
          lastLat: 22.3039,
          lastLng: 70.8022,
          lastSentAt: baseTime,
          currentLat: 22.3059,
          currentLng: 70.8022,
          now: baseTime.add(const Duration(minutes: 2)),
        ),
        isTrue,
      );

      // Stationary (0m), 30 min elapsed -> SEND
      expect(
        BackgroundLocationService.shouldSendLocationUpdate(
          lastLat: 22.3039,
          lastLng: 70.8022,
          lastSentAt: baseTime,
          currentLat: 22.3039,
          currentLng: 70.8022,
          now: baseTime.add(const Duration(minutes: 30)),
        ),
        isTrue,
      );

      final parsedStatus = BackgroundTrackingStatus.fromMap({
        'isTracking': true,
        'employeeId': '47',
        'dateKey': '2026-12-30',
        'serviceRunning': true,
        'sentCount': 2,
      });
      expect(parsedStatus.isTracking, isTrue);
      expect(parsedStatus.serviceRunning, isTrue);
      expect(parsedStatus.sentCount, 2);
    });

    test('Constant provides non-empty Google Maps key from app_constant.dart', () {
      expect(Constant.googleMapKey, isNotEmpty);
      expect(Constant().mapKey, Constant.googleMapKey);
    });

    test('LocationService.formatPlacemark cleans Plus Codes and duplicates', () {
      const placemark = Placemark(
        street: '8R3X+2P4',
        subLocality: 'Kalawad Road',
        locality: 'Rajkot',
        administrativeArea: 'Gujarat',
      );
      expect(
        LocationService.formatPlacemark(placemark),
        'Kalawad Road, Rajkot, Gujarat',
      );
    });
  });

  group('Attendance Location APIs in FirestoreService', () {
    test('submitClockIn and submitClockOut send latitude, longitude, and address', () async {
      final recorded = <({String method, String url, dynamic body})>[];
      final service = _createTestFirestoreService((options) async {
        recorded.add((
          method: options.method,
          url: options.uri.toString(),
          body: options.data,
        ));
        return _jsonResponse({'status': true, 'data': {}});
      });

      await service.submitClockIn(
        uid: '47',
        employeeId: '47',
        employeeName: 'Mahen',
        latitude: 22.3039,
        longitude: 70.8022,
        address: 'Rajkot Office',
      );

      await service.submitClockOut(
        uid: '47',
        employeeId: '47',
        employeeName: 'Mahen',
        latitude: 22.3180,
        longitude: 70.8150,
        address: 'Kalawad Road, Rajkot',
      );

      final clockInReq = recorded.firstWhere(
        (r) => r.url.endsWith('/api/attendance/clock-in'),
      );
      expect(clockInReq.method, 'POST');
      expect(clockInReq.body, {
        'employee_id': 47,
        'latitude': 22.3039,
        'longitude': 70.8022,
        'address': 'Rajkot Office',
      });

      final clockOutReq = recorded.firstWhere(
        (r) => r.url.endsWith('/api/attendance/clock-out'),
      );
      expect(clockOutReq.method, 'POST');
      expect(clockOutReq.body, {
        'employee_id': 47,
        'latitude': 22.3180,
        'longitude': 70.8150,
        'address': 'Kalawad Road, Rajkot',
      });
    });

    test('submitLocationUpdate posts formatted payload to /api/attendance/location', () async {
      RequestOptions? captured;
      final service = _createTestFirestoreService((options) async {
        captured = options;
        return _jsonResponse({'status': true});
      });

      await service.submitLocationUpdate(
        employeeId: '47',
        latitude: 22.3180,
        longitude: 70.8150,
        address: 'Kalawad Road, Rajkot',
        recordedAt: DateTime(2026, 12, 26, 10, 30, 0),
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(
        captured!.uri.toString(),
        'https://hrms.luckyenterprise.co/api/attendance/location',
      );
      expect(captured!.data, {
        'employee_id': 47,
        'latitude': 22.3180,
        'longitude': 70.8150,
        'address': 'Kalawad Road, Rajkot',
        'recorded_at': '2026-12-26 10:30:00',
      });
    });

    test('loadDailyLocationHistory calls GET /api/attendance/location-history/{id}?date=...', () async {
      RequestOptions? captured;
      final service = _createTestFirestoreService((options) async {
        captured = options;
        return _jsonResponse({
          'status': true,
          'date': '2026-12-26',
          'total_distance_km': 5.65,
          'data': [
            {
              'id': 1,
              'employee_id': 47,
              'latitude': 22.3039,
              'longitude': 70.8022,
              'address': 'Rajkot Office',
              'recorded_at': '2026-12-26 09:00:00',
            },
            {
              'id': 2,
              'employee_id': 47,
              'latitude': 22.3180,
              'longitude': 70.8150,
              'address': 'Kalawad Road, Rajkot',
              'recorded_at': '2026-12-26 10:30:00',
            },
          ],
        });
      });

      final result = await service.loadDailyLocationHistory(
        '47',
        date: '2026-12-26',
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'GET');
      expect(
        captured!.uri.toString(),
        'https://hrms.luckyenterprise.co/api/attendance/location-history/47?date=2026-12-26',
      );
      expect(result.effectiveTotalDistanceKm, 5.65);
      expect(result.points.length, 2);
      expect(result.points[1].displayAddress, 'Kalawad Road, Rajkot');
    });
  });

  group('HistoryScreen, MapScreen, ClockInScreen & HomeScreen UI', () {
    testWidgets('HistoryScreen shows covered KM and opens MapScreen on View More tap', (tester) async {
      final records = [
        ClockInRecord(
          uid: '47',
          employeeId: '47',
          employeeName: 'Staff User',
          clockedAt: DateTime(2026, 12, 26, 9, 0),
          clockOutAt: DateTime(2026, 12, 26, 18, 30),
          dateKey: '2026-12-26',
          status: 'present',
          workingHours: '9.50',
          totalDistanceKm: 12.45,
        ),
      ];

      final locationHistory = DailyLocationHistory(
        date: '2026-12-26',
        totalDistanceKm: 12.45,
        points: [
          LocationPoint(
            id: 1,
            employeeId: '47',
            latitude: 22.3039,
            longitude: 70.8022,
            address: 'Rajkot Office',
            recordedAt: DateTime(2026, 12, 26, 9, 0),
          ),
          LocationPoint(
            id: 2,
            employeeId: '47',
            latitude: 22.3180,
            longitude: 70.8150,
            address: 'Kalawad Road, Rajkot',
            recordedAt: DateTime(2026, 12, 26, 10, 30),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HistoryScreen(
            employeeId: '47',
            initialRecords: records,
            initialLocationHistories: {'2026-12-26': locationHistory},
            mapBuilderOverride: (context, points, selectedIndex, onSelect) {
              return Container(
                key: const ValueKey('google_map_stub'),
                color: Colors.blueGrey.shade50,
                alignment: Alignment.center,
                child: Text('GoogleMapPoints:${points.length}'),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Attendance History'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Attendance Days'), findsOneWidget);
      expect(find.text('Total KM Covered'), findsOneWidget);
      expect(find.text('RECENT LOGS'), findsOneWidget);
      expect(find.text('1 record'), findsOneWidget);
      expect(find.text('PRESENT'), findsOneWidget);
      expect(find.text('9.50'), findsOneWidget);
      expect(find.text('Shift logged'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.text('12.45 km'), findsOneWidget);
      expect(find.text('Covered: 12.45 km'), findsOneWidget);
      expect(find.text('View More'), findsOneWidget);

      await tester.tap(find.text('View More'));
      await tester.pumpAndSettle();

      expect(find.byType(AttendanceLocationMapScreen), findsOneWidget);
      expect(find.text('Route & Distance Map'), findsOneWidget);
      expect(find.text('12.45 km'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Rajkot Office'), findsOneWidget);
      expect(find.text('Kalawad Road, Rajkot'), findsOneWidget);
      expect(find.byKey(const ValueKey('google_map_stub')), findsOneWidget);
      expect(find.text('GoogleMapPoints:2'), findsOneWidget);
    });

    testWidgets(
        'HistoryScreen renders ON LEAVE and PRESENT Stitch cards on narrow phone without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final records = [
        ClockInRecord(
          uid: '125',
          employeeId: '125',
          employeeName: 'Test',
          clockedAt: DateTime(2026, 12, 24),
          hasClockIn: false,
          dateKey: '2026-12-24',
          status: 'on_leave',
          workingHours: '0.00',
          totalDistanceKm: 0.0,
          notes: 'Leave: First Half',
        ),
        ClockInRecord(
          uid: '125',
          employeeId: '125',
          employeeName: 'Test',
          clockedAt: DateTime(2026, 12, 23, 12, 17),
          clockOutAt: DateTime(2026, 12, 23, 12, 20),
          dateKey: '2026-12-23',
          status: 'present',
          workingHours: '0.05',
          totalDistanceKm: 0.0,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: HistoryScreen(
            employeeId: '125',
            initialRecords: records,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Attendance History'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('2 records'), findsOneWidget);
      expect(find.text('24 Dec'), findsOneWidget);
      expect(find.text('23 Dec'), findsOneWidget);
      expect(find.text('ON LEAVE'), findsOneWidget);
      expect(find.text('PRESENT'), findsOneWidget);
      expect(find.text('Leave: First Half'), findsOneWidget);
      expect(find.text('Shift logged'), findsOneWidget);
      expect(find.text('View More'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HistoryScreen keeps centered AppBar fixed while KPI hero card and list scroll',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final records = List.generate(
        5,
        (i) => ClockInRecord(
          uid: '125',
          employeeId: '125',
          employeeName: 'Staff Member ${i + 1}',
          clockedAt: DateTime(2026, 12, 24 - i, 9, 30),
          clockOutAt: DateTime(2026, 12, 24 - i, 18, 0),
          dateKey: '2026-12-${(24 - i).toString().padLeft(2, '0')}',
          status: 'present',
          workingHours: '8.50',
          totalDistanceKm: 1.5,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HistoryScreen(
            employeeId: '125',
            initialRecords: records,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getCenter(find.text('Attendance History')).dx,
        closeTo(180.0, 1.0),
      );
      expect(find.byTooltip('Menu'), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsOneWidget);
      final menuBeforeY = tester.getTopLeft(find.byTooltip('Menu')).dy;
      final headerBeforeY =
          tester.getTopLeft(find.text('Attendance History')).dy;
      final sectionBeforeY = tester.getTopLeft(find.text('RECENT LOGS')).dy;
      final firstItemBeforeY =
          tester.getTopLeft(find.text('Staff Member 1')).dy;

      await tester.drag(find.byType(ListView), const Offset(0, -80));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.byTooltip('Menu')).dy, menuBeforeY);
      expect(
        tester.getTopLeft(find.text('Attendance History')).dy,
        headerBeforeY,
      );
      expect(
        tester.getTopLeft(find.text('RECENT LOGS')).dy,
        lessThan(sectionBeforeY),
      );
      expect(
        tester.getTopLeft(find.text('Staff Member 1')).dy,
        lessThan(firstItemBeforeY),
      );

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HistoryScreen centers loading indicator inside list viewport below hero card',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final completer = Completer<void>();
      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        await completer.future;
        return _jsonResponse({'status': true, 'data': []});
      });
      final apiClient = ApiClient(dio: dio);

      await tester.pumpWidget(
        MaterialApp(
          home: HistoryScreen(
            employeeId: '125',
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(OmJayStitchCenteredPane), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final spinnerCenter =
          tester.getCenter(find.byType(CircularProgressIndicator));
      final loaderCenterRect = tester.getRect(
        find
            .ancestor(
              of: find.byType(CircularProgressIndicator),
              matching: find.byType(Center),
            )
            .first,
      );
      expect(spinnerCenter.dx, closeTo(180.0, 1.0));
      expect(spinnerCenter.dy, closeTo(loaderCenterRect.center.dy, 1.0));
      expect(loaderCenterRect.height, greaterThan(300.0));

      completer.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('AttendanceLocationMapScreen refreshes route history cleanly without controller errors', (tester) async {
      var callCount = 0;
      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        callCount++;
        return _jsonResponse({
          'status': true,
          'date': '2026-12-29',
          'total_distance_km': callCount == 1 ? 0.0 : 3.72,
          'data': [
            {
              'id': 1,
              'employee_id': 125,
              'latitude': 22.2926392,
              'longitude': 70.7696303,
              'address': 'Madhuvan Society, Rajkot',
              'recorded_at': '2026-12-29 11:58:32',
            },
            if (callCount > 1)
              {
                'id': 2,
                'employee_id': 125,
                'latitude': 22.2926745,
                'longitude': 70.7696529,
                'address': 'Golden Park, Rajkot',
                'recorded_at': '2026-12-29 12:04:12',
              },
          ],
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceLocationMapScreen(
            employeeId: '125',
            date: '2026-12-29',
            firestoreService: FirestoreService(
              apiClient: ApiClient(dio: dio),
              storage: StorageService(),
            ),
            mapBuilderOverride: (context, points, selectedIndex, onSelect) {
              return Container(
                key: const ValueKey('google_map_stub'),
                alignment: Alignment.center,
                child: Text('StubPoints:${points.length}'),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('StubPoints:1'), findsOneWidget);
      expect(find.text('0.00 km'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);

      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      expect(callCount, 2);
      expect(find.text('StubPoints:2'), findsOneWidget);
      expect(find.text('3.72 km'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'AttendanceLocationMapScreen renders Stitch summary, timeline sheet, and centered loader at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final completer = Completer<void>();
      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        await completer.future;
        return _jsonResponse({
          'status': true,
          'date': '2026-12-30',
          'total_distance_km': 6.32,
          'data': [
            {
              'id': 1,
              'employee_id': 125,
              'latitude': 22.29264,
              'longitude': 70.76963,
              'address': 'Madhuvan Society, Rajkot',
              'recorded_at': '2026-12-30 17:45:00',
            },
            {
              'id': 2,
              'employee_id': 125,
              'latitude': 22.24324,
              'longitude': 70.79996,
              'address': 'Samrat Industrial Area, Rajkot',
              'recorded_at': '2026-12-30 17:46:00',
            },
          ],
        });
      });

      int? selectedFromTap;
      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceLocationMapScreen(
            employeeId: '125',
            date: '2026-12-30',
            firestoreService: FirestoreService(
              apiClient: ApiClient(dio: dio),
              storage: StorageService(),
            ),
            mapBuilderOverride: (context, points, selectedIndex, onSelect) {
              selectedFromTap = selectedIndex;
              return Container(
                key: const ValueKey('google_map_stub'),
                color: const Color(0xFFE9F1FF),
              );
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final spinnerCenter =
          tester.getCenter(find.byType(CircularProgressIndicator));
      expect(spinnerCenter.dx, closeTo(180.0, 1.0));
      expect(spinnerCenter.dy, closeTo(340.0, 30.0));

      completer.complete();
      await tester.pumpAndSettle();

      expect(
        tester.getCenter(find.text('Route & Distance Map')).dx,
        closeTo(180.0, 1.0),
      );
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.text('Total Distance Covered'), findsOneWidget);
      expect(find.text('6.32 km'), findsOneWidget);
      expect(find.text('GPS Stops'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('GPS STOPS TIMELINE'), findsOneWidget);
      expect(find.text('2 Checkpoints'), findsOneWidget);
      expect(find.text('Start Point'), findsOneWidget);
      expect(find.text('End Point'), findsOneWidget);
      expect(find.text('S'), findsOneWidget);
      expect(find.text('E'), findsOneWidget);
      expect(find.text('Madhuvan Society, Rajkot'), findsOneWidget);
      expect(find.text('Samrat Industrial Area, Rajkot'), findsOneWidget);
      expect(find.byTooltip('Satellite View'), findsOneWidget);
      expect(find.byTooltip('Fit Route'), findsOneWidget);
      expect(find.byTooltip('Zoom In'), findsOneWidget);
      expect(find.byTooltip('Zoom Out'), findsOneWidget);

      await tester.ensureVisible(find.text('Samrat Industrial Area, Rajkot'));
      await tester.tap(find.text('Samrat Industrial Area, Rajkot'));
      await tester.pumpAndSettle();
      expect(selectedFromTap, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ClockInScreen forcefully blocks when background location ("Allow all the time") is missing', (tester) async {
      final employee = Employee(
        uid: '47',
        id: '47',
        name: 'Mahen',
        embeddings: const {
          'front': [0.5, 0.5, 0.5],
        },
        registeredAt: DateTime(2026, 12, 20),
      );

      final blockingLocationService = LocationService(
        gateOverride: ({
          required bool requireAlways,
          required bool requireNotification,
          required bool requireBatteryUnrestricted,
        }) async {
          return const LocationGateResult(
            issue: LocationIssue.backgroundLocationRequired,
            gpsEnabled: true,
            foregroundGranted: true,
            backgroundGranted: false,
            notificationGranted: true,
            batteryOptimizationIgnored: true,
            title: 'Background Location Mandatory',
            message: 'Please select Allow all the time.',
            primaryActionLabel: 'Allow All The Time',
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ClockInScreen(
            initialEmployee: employee,
            action: AttendanceAction.clockIn,
            spoofDetector: _FakeSpoofDetector(),
            locationService: blockingLocationService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Background Location Mandatory'), findsOneWidget);
      expect(find.text('Allow All The Time'), findsOneWidget);
      expect(
        find.text('Background Location ("Allow all the time")'),
        findsOneWidget,
      );
    });

    testWidgets('HomeScreen displays mandatory background location warning while On Duty if revoked', (tester) async {
      final todayStr = FirestoreService.formatDateKey(DateTime.now());
      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        final path = options.uri.toString();
        if (path.contains('/face-data/')) {
          return _jsonResponse({
            'status': true,
            'data': {
              'user_id': 47,
              'embeddings': {
                'front': [0.1, 0.2],
              },
            },
          });
        }
        if (path.contains('/attendance/history/')) {
          return _jsonResponse({
            'status': true,
            'data': [
              {
                'id': 1,
                'employee_id': 47,
                'date': todayStr,
                'clock_in': '09:00',
                'clock_out': null,
                'total_distance_km': '3.50',
                'status': 'present',
              },
            ],
          });
        }
        if (path.contains('/profile')) {
          return _jsonResponse({'status': false, 'message': 'skip'});
        }
        return _jsonResponse({'status': true});
      });

      final apiClient = ApiClient(dio: dio);
      final locationService = LocationService(
        inspectOverride: ({
          required bool requireAlways,
          required bool requireNotification,
          required bool requireBatteryUnrestricted,
        }) async {
          return const LocationGateResult(
            issue: LocationIssue.backgroundLocationRequired,
            gpsEnabled: true,
            foregroundGranted: true,
            backgroundGranted: false,
            notificationGranted: true,
            batteryOptimizationIgnored: true,
            title: 'Background Location Mandatory',
            message: 'Allow all the time is required while on duty.',
            primaryActionLabel: 'Allow All The Time',
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '47',
                displayName: 'Mahen',
                email: 'staff@omjay.com',
              ),
            ),
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
            profileService: HrmsProfileService(apiClient: apiClient),
            locationService: locationService,
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ON DUTY'), findsOneWidget);
      expect(find.text('Background Location Mandatory'), findsOneWidget);
      expect(find.text('Allow All The Time'), findsOneWidget);
      expect(find.text('Distance Covered: 3.50 km'), findsOneWidget);
    });

    testWidgets(
        'HomeScreen restarts stopped location service and checks >200m location delta when running',
        (tester) async {
      final todayStr = FirestoreService.formatDateKey(DateTime.now());
      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        final path = options.uri.toString();
        if (path.contains('/face-data/')) {
          return _jsonResponse({
            'status': true,
            'data': {
              'user_id': 47,
              'embeddings': {
                'front': [0.1, 0.2],
              },
            },
          });
        }
        if (path.contains('/attendance/history/')) {
          return _jsonResponse({
            'status': true,
            'data': [
              {
                'id': 1,
                'employee_id': 47,
                'date': todayStr,
                'clock_in': '09:00',
                'clock_out': null,
                'total_distance_km': '1.25',
                'status': 'present',
              },
            ],
          });
        }
        if (path.contains('/profile')) {
          return _jsonResponse({'status': false, 'message': 'skip'});
        }
        return _jsonResponse({'status': true});
      });

      final apiClient = ApiClient(dio: dio);
      final readyLocationService = LocationService(
        inspectOverride: ({
          required bool requireAlways,
          required bool requireNotification,
          required bool requireBatteryUnrestricted,
        }) async =>
            LocationGateResult.ready(),
      );

      // Case 1: Prefs say isTracking=true, but serviceRunning=false (killed by OS)
      final stoppedFakeBg = _FakeBackgroundLocationService(
        BackgroundTrackingStatus(
          isTracking: true,
          employeeId: '47',
          dateKey: todayStr,
          serviceRunning: false,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            key: const ValueKey('restarted_service'),
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '47',
                displayName: 'Mahen',
                email: 'staff@omjay.com',
              ),
            ),
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
            profileService: HrmsProfileService(apiClient: apiClient),
            locationService: readyLocationService,
            backgroundLocationService: stoppedFakeBg,
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(stoppedFakeBg.startCalls, 1);
      expect(stoppedFakeBg.lastStartedEmployeeId, '47');
      expect(stoppedFakeBg.lastStartedDateKey, todayStr);

      // Case 2: Service already running -> triggers active checkLocationIfNeeded
      final runningFakeBg = _FakeBackgroundLocationService(
        BackgroundTrackingStatus(
          isTracking: true,
          employeeId: '47',
          dateKey: todayStr,
          serviceRunning: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            key: const ValueKey('running_service'),
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '47',
                displayName: 'Mahen',
                email: 'staff@omjay.com',
              ),
            ),
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
            profileService: HrmsProfileService(apiClient: apiClient),
            locationService: readyLocationService,
            backgroundLocationService: runningFakeBg,
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(runningFakeBg.startCalls, 0);
      expect(runningFakeBg.checkCalls, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('staff_type (field vs backoffice) & 100m office geofence', () {
    test('HrmsProfile parses staff_type, office lat/lng, allowed_radius_meters, and shift map', () {
      final backofficeProfile = HrmsProfile.fromJson({
        'user': {
          'id': 47,
          'name': 'NIRAJ RATHOD',
          'email': 'NIRAJR@GMAIL.COM',
          'employee': {
            'id': 43,
            'staff_type': 'backoffice',
            'office_address': '104-105 ORBIT PLAZA, RAJKOT-360001',
          },
        },
        'face_registered': true,
        'employment_details': {
          'branch': 'LUCKY ENTERPRISE',
          'department': 'Sales Person',
          'staff_type': 'backoffice',
          'office_latitude': 22.2915,
          'office_longitude': 70.7932,
          'allowed_radius_meters': 100,
          'shift': {
            'name': 'morning',
            'start_time': '09:00',
            'end_time': '19:00',
          },
        },
      });

      expect(backofficeProfile.staffType, 'backoffice');
      expect(backofficeProfile.isBackofficeStaff, isTrue);
      expect(backofficeProfile.isFieldStaff, isFalse);
      expect(backofficeProfile.requiresOfficeGeofence, isTrue);
      expect(backofficeProfile.hasOfficeCoordinates, isTrue);
      expect(backofficeProfile.officeLatitude, 22.2915);
      expect(backofficeProfile.officeLongitude, 70.7932);
      expect(backofficeProfile.allowedRadiusMeters, 100.0);
      expect(backofficeProfile.shiftName, 'morning (09:00 - 19:00)');

      final fieldProfile = HrmsProfile.fromJson({
        'user': {'id': 125, 'name': 'Test', 'email': 'test211@gmail.com'},
        'face_registered': true,
        'employment_details': {
          'staff_type': 'field',
          'office_latitude': 22.2915,
          'office_longitude': 70.7932,
          'allowed_radius_meters': 100,
        },
      });

      expect(fieldProfile.isFieldStaff, isTrue);
      expect(fieldProfile.isBackofficeStaff, isFalse);
      expect(fieldProfile.requiresOfficeGeofence, isFalse);
    });

    test('evaluateOfficeGeofence enforces 100m only for backoffice with coordinates', () {
      // Field staff 5km away -> allowed
      final fieldCheck = LocationService.evaluateOfficeGeofence(
        requiresOfficeGeofence: false,
        officeLatitude: 22.2915,
        officeLongitude: 70.7932,
        allowedRadiusMeters: 100,
        currentLatitude: 22.3400,
        currentLongitude: 70.7932,
      );
      expect(fieldCheck.enforced, isFalse);
      expect(fieldCheck.withinRadius, isTrue);

      // Backoffice with null coordinates -> not locked out
      final missingCoords = LocationService.evaluateOfficeGeofence(
        requiresOfficeGeofence: true,
        officeLatitude: null,
        officeLongitude: null,
        allowedRadiusMeters: 100,
        currentLatitude: 22.3400,
        currentLongitude: 70.7932,
      );
      expect(missingCoords.enforced, isFalse);
      expect(missingCoords.withinRadius, isTrue);

      // Backoffice ~44m away -> within 100m
      final inside = LocationService.evaluateOfficeGeofence(
        requiresOfficeGeofence: true,
        officeLatitude: 22.2915,
        officeLongitude: 70.7932,
        allowedRadiusMeters: 100,
        currentLatitude: 22.2919,
        currentLongitude: 70.7932,
      );
      expect(inside.enforced, isTrue);
      expect(inside.withinRadius, isTrue);
      expect(inside.distanceMeters, lessThan(100));

      // Backoffice ~333m away -> outside 100m
      final outside = LocationService.evaluateOfficeGeofence(
        requiresOfficeGeofence: true,
        officeLatitude: 22.2915,
        officeLongitude: 70.7932,
        allowedRadiusMeters: 100,
        currentLatitude: 22.2945,
        currentLongitude: 70.7932,
      );
      expect(outside.enforced, isTrue);
      expect(outside.withinRadius, isFalse);
      expect(outside.distanceMeters, greaterThan(300));
    });

    testWidgets(
        'ClockInScreen blocks backoffice staff outside 100m radius on clock-in and clock-out',
        (tester) async {
      final employee = Employee(
        uid: '47',
        id: '47',
        name: 'NIRAJ RATHOD',
        embeddings: const {
          'front': [0.5, 0.5, 0.5],
        },
        registeredAt: DateTime(2026, 12, 26),
      );
      final backofficeProfile = HrmsProfile.fromJson({
        'user': {
          'id': 47,
          'name': 'NIRAJ RATHOD',
          'email': 'NIRAJR@GMAIL.COM',
          'employee': {
            'id': 43,
            'staff_type': 'backoffice',
            'office_address': '104-105 ORBIT PLAZA, RAJKOT-360001',
          },
        },
        'face_registered': true,
        'employment_details': {
          'staff_type': 'backoffice',
          'office_latitude': 22.2915,
          'office_longitude': 70.7932,
          'allowed_radius_meters': 100,
        },
      });

      final readyFarLocationService = LocationService(
        gateOverride: ({
          required bool requireAlways,
          required bool requireNotification,
          required bool requireBatteryUnrestricted,
        }) async =>
            LocationGateResult.ready(),
        captureOverride: () async => CapturedLocation(
          latitude: 22.2960,
          longitude: 70.7932,
          address: 'Kalawad Road, Rajkot',
          capturedAt: DateTime(2026, 12, 26, 10, 0),
        ),
      );

      for (final action in [AttendanceAction.clockIn, AttendanceAction.clockOut]) {
        await tester.pumpWidget(
          MaterialApp(
            home: ClockInScreen(
              initialEmployee: employee,
              initialHrmsProfile: backofficeProfile,
              action: action,
              spoofDetector: _FakeSpoofDetector(),
              locationService: readyFarLocationService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Outside Office Area'), findsOneWidget);
        expect(find.text('Geofence Verification'), findsOneWidget);
        expect(find.text('Distance from Office'), findsOneWidget);
        expect(find.text('Allowed Radius'), findsOneWidget);
        expect(find.text('100 m'), findsOneWidget);
        expect(find.text('Your Current Location'), findsOneWidget);
        expect(find.text('Kalawad Road, Rajkot'), findsOneWidget);
        expect(find.text('Office Address'), findsOneWidget);
        expect(
          find.text('104-105 ORBIT PLAZA, RAJKOT-360001'),
          findsOneWidget,
        );
        expect(find.text('Check Location Again'), findsOneWidget);
        expect(find.text('Back'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back), findsOneWidget);
        expect(find.byIcon(Icons.refresh), findsNothing);
      }
    });

    testWidgets(
        'ClockInScreen renders Stitch geofence UI cleanly at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final employee = Employee(
        uid: '47',
        id: '47',
        name: 'NIRAJ RATHOD',
        embeddings: const {
          'front': [0.5, 0.5, 0.5],
        },
        registeredAt: DateTime(2026, 12, 26),
      );
      final backofficeProfile = HrmsProfile.fromJson({
        'user': {
          'id': 47,
          'name': 'NIRAJ RATHOD',
          'email': 'NIRAJR@GMAIL.COM',
          'employee': {
            'id': 43,
            'staff_type': 'backoffice',
            'office_address':
                '104-105 ORBIT PLAZA, DR. YAGNIK ROAD, NEAR SWAMI VIVEKANANAD STATUE, RAJKOT-360001',
          },
        },
        'face_registered': true,
        'employment_details': {
          'staff_type': 'backoffice',
          'office_latitude': 22.2915,
          'office_longitude': 70.7932,
          'allowed_radius_meters': 100,
        },
      });

      final readyFarLocationService = LocationService(
        gateOverride: ({
          required bool requireAlways,
          required bool requireNotification,
          required bool requireBatteryUnrestricted,
        }) async =>
            LocationGateResult.ready(),
        captureOverride: () async => CapturedLocation(
          latitude: 22.8960,
          longitude: 70.7932,
          address: 'PH5H+9CF, Jetalsar, Gujarat 360360, India, Jetpur',
          capturedAt: DateTime(2026, 12, 26, 10, 0),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ClockInScreen(
            initialEmployee: employee,
            initialHrmsProfile: backofficeProfile,
            action: AttendanceAction.clockIn,
            spoofDetector: _FakeSpoofDetector(),
            locationService: readyFarLocationService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Clock In'), findsOneWidget);
      expect(find.text('Geofence Verification'), findsOneWidget);
      expect(find.text('Outside Office Area'), findsOneWidget);
      expect(find.text('100 m'), findsOneWidget);
      expect(find.text('Check Location Again'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'ClockInScreen does not block field staff outside 100m office radius',
        (tester) async {
      final employee = Employee(
        uid: '125',
        id: '125',
        name: 'Test',
        embeddings: const {
          'front': [0.5, 0.5, 0.5],
        },
        registeredAt: DateTime(2026, 12, 26),
      );
      final fieldProfile = HrmsProfile.fromJson({
        'user': {
          'id': 125,
          'name': 'Test',
          'email': 'test211@gmail.com',
        },
        'face_registered': true,
        'employment_details': {
          'staff_type': 'field',
          'office_latitude': 22.2915,
          'office_longitude': 70.7932,
          'allowed_radius_meters': 100,
        },
      });

      var preScanCaptureCalled = false;
      final readyFarLocationService = LocationService(
        gateOverride: ({
          required bool requireAlways,
          required bool requireNotification,
          required bool requireBatteryUnrestricted,
        }) async =>
            LocationGateResult.ready(),
        captureOverride: () async {
          preScanCaptureCalled = true;
          return CapturedLocation(
            latitude: 22.3500,
            longitude: 70.8500,
            address: 'Remote Field Site, Rajkot',
            capturedAt: DateTime(2026, 12, 26, 10, 0),
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ClockInScreen(
            initialEmployee: employee,
            initialHrmsProfile: fieldProfile,
            action: AttendanceAction.clockIn,
            spoofDetector: _FakeSpoofDetector(),
            locationService: readyFarLocationService,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Field staff bypasses the 100m office geofence check before scanning.
      expect(preScanCaptureCalled, isFalse);
      expect(find.text('Outside Office Area'), findsNothing);
    });
  });
}
