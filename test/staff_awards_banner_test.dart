import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img;
import 'package:omjaycargo/common_widget/award_banner_slider.dart';
import 'package:omjaycargo/data/controller/dashboard_controller.dart';
import 'package:omjaycargo/data/models/awards_model.dart';
import 'package:omjaycargo/data/models/dashboard_model.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/dashboard.dart';
import 'package:omjaycargo/staff/models/employee.dart';
import 'package:omjaycargo/staff/models/hrms_profile.dart';
import 'package:omjaycargo/staff/screens/home_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/firestore_service.dart';
import 'package:omjaycargo/staff/services/hrms_awards_service.dart';
import 'package:omjaycargo/staff/services/hrms_profile_service.dart';
import 'package:omjaycargo/staff/services/location_service.dart';
import 'package:omjaycargo/staff/services/storage_service.dart';
import 'package:omjaycargo/staff/widgets/staff_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestCustomerDashboardController extends DashboardController {
  @override
  Future<void> dashboard(String customerId) async {
    dashBoardResponse.value = DashboardResponse(
      result: true,
      message: 'Fetched successfully',
      data: DashBoardData(
        bookingDetails: 120,
        invoice: 14,
        outstandingAmt: 4500,
      ),
    );
  }
}

class _MockDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockDioAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeHttpClient implements HttpClient {
  final int statusCode;
  final Uint8List bodyBytes;

  _FakeHttpClient({required this.statusCode, required this.bodyBytes});

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    return _FakeHttpClientRequest(
      statusCode: statusCode,
      bodyBytes: bodyBytes,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  final int statusCode;
  final Uint8List bodyBytes;

  _FakeHttpClientRequest({
    required this.statusCode,
    required this.bodyBytes,
  });

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async {
    return _FakeHttpClientResponse(
      statusCode: statusCode,
      bodyBytes: bodyBytes,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  final int statusCode;
  final Uint8List bodyBytes;

  _FakeHttpClientResponse({
    required this.statusCode,
    required this.bodyBytes,
  });

  @override
  int get contentLength => bodyBytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable(<List<int>>[bodyBytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Uint8List _createValidPngBytes() {
  final image = img.Image(width: 8, height: 4);
  return Uint8List.fromList(img.encodePng(image));
}

ResponseBody _jsonResponse(Map<String, dynamic> payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  setUp(() {
    PaintingBinding.instance.imageCache.clear();
  });

  tearDown(() {
    Get.reset();
    debugNetworkImageHttpClientProvider = null;
    PaintingBinding.instance.imageCache.clear();
  });

  test('AwardsResponse parses payload and uses certificate_url only', () {
    const certUrl =
        'https://hrms.luckyenterprise.co/storage/media/jebIUJdWdrKwnvlvPCsrXrPjjdzS4T92sz6W4ivx.png';

    final response = AwardsResponse.fromJson({
      'status': true,
      'data': [
        {
          'id': 2,
          'employee_id': 47,
          'award_type_id': 4,
          'award_date': '2026-12-26',
          'gift': 'trophy',
          'monetary_value': null,
          'description': 'testing',
          'certificate': 'jebIUJdWdrKwnvlvPCsrXrPjjdzS4T92sz6W4ivx.png',
          'photo': null,
          'status': 'given',
          'certificate_url': certUrl,
          'photo_url': null,
          'award_type': {
            'id': 4,
            'name': 'Just for test',
            'description': 'Just for test',
            'status': 'active',
          },
          'employee': {
            'id': 47,
            'name': 'NIRAJ RATHOD',
            'email': 'NIRAJR@GMAIL.COM',
          },
        },
        {
          'id': 3,
          'certificate_url': null,
          'photo_url':
              'https://hrms.luckyenterprise.co/storage/media/photo-only.png',
        },
        {
          'id': 4,
          'certificate_url': '',
        },
        {
          'id': 5,
          'certificate_url': 'null',
        },
      ],
    });

    expect(response.status, isTrue);
    expect(response.data, hasLength(4));
    expect(response.visibleAwards, hasLength(1));
    expect(response.visibleAwards.first.id, 2);
    expect(response.visibleAwards.first.resolvedCertificateUrl, certUrl);
    expect(response.visibleAwards.first.awardType?.name, 'Just for test');
    expect(response.visibleAwards.first.employee?.name, 'NIRAJ RATHOD');
  });

  test('HrmsAwardsService fetches GET /api/awards without token and handles errors',
      () async {
    const certUrl =
        'https://hrms.luckyenterprise.co/storage/media/jebIUJdWdrKwnvlvPCsrXrPjjdzS4T92sz6W4ivx.png';

    FlutterSecureStorage.setMockInitialValues({'Token': 'should-not-be-sent'});
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();

    RequestOptions? capturedOptions;
    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options) async {
      capturedOptions = options;
      return _jsonResponse({
        'status': true,
        'data': [
          {'id': 2, 'certificate_url': certUrl, 'photo_url': null},
          {
            'id': 3,
            'certificate_url': null,
            'photo_url': 'https://hrms.luckyenterprise.co/storage/media/x.png',
          },
        ],
      });
    });

    final service = HrmsAwardsService(apiClient: ApiClient(dio: dio));
    final awards = await service.fetchVisibleAwards();

    expect(capturedOptions, isNotNull);
    expect(capturedOptions!.uri.toString(), AppUrl.awards);
    expect(capturedOptions!.method, 'GET');
    expect(capturedOptions!.headers['Authorization'], isNull);
    expect(awards, hasLength(1));
    expect(awards.first.resolvedCertificateUrl, certUrl);

    final failingDio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    failingDio.httpClientAdapter = _MockDioAdapter((options) async {
      return _jsonResponse({'status': false, 'message': 'error'}, statusCode: 500);
    });
    final failingService =
        HrmsAwardsService(apiClient: ApiClient(dio: failingDio));
    expect(await failingService.fetchVisibleAwards(), isEmpty);
  });

  testWidgets(
      'Customer Dashboard does not show AwardBannerSlider and keeps bottom asset banner',
      (tester) async {
    tester.view.physicalSize = const Size(600, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await Future.wait<void>([
      PreferenceManager.setIsUserLoggedIn(true),
      PreferenceManager.setUserId(16),
      PreferenceManager.setFirstName('GENIUS ORTHO PVT LTD'),
      PreferenceManager.setAgentCode('R16'),
    ]);
    Get.put<DashboardController>(_TestCustomerDashboardController());

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Dashboard(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AwardBannerSlider), findsNothing);
    final bottomImages = tester.widgetList<Image>(find.byType(Image)).where(
          (w) =>
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  'assets/images/IMG_20251103_101032.png',
        );
    expect(bottomImages, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Staff HomeScreen loads /api/awards and renders banner below subtitle and above grid',
      (tester) async {
    const certUrl =
        'https://hrms.luckyenterprise.co/storage/media/staff-award.png';
    final pngBytes = _createValidPngBytes();
    debugNetworkImageHttpClientProvider =
        () => _FakeHttpClient(statusCode: 200, bodyBytes: pngBytes);

    try {
      tester.view.physicalSize = const Size(600, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await PreferenceManager.init();

      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        final url = options.uri.toString();
        if (url == AppUrl.awards) {
          return _jsonResponse({
            'status': true,
            'data': [
              {'id': 2, 'certificate_url': certUrl, 'photo_url': null},
              {'id': 3, 'certificate_url': null},
            ],
          });
        }
        if (url.contains('/face-data/')) {
          return _jsonResponse({
            'status': true,
            'data': {
              'id': 2,
              'user_id': 125,
              'embeddings': {
                'front': [0.1, 0.2],
              },
            },
          });
        }
        if (url.contains('/attendance/history/')) {
          return _jsonResponse({'status': true, 'data': []});
        }
        if (url.contains('/profile')) {
          return _jsonResponse({
            'status': true,
            'data': {
              'user': {
                'id': 125,
                'name': 'Niraj Rathod',
                'email': 'nirajr@gmail.com',
                'status': 'active',
                'employee': {
                  'id': 47,
                  'employee_id': 'EMP000047',
                  'branch': {'id': 2, 'name': 'LUCKY ENTERPRISE'},
                  'department': {'id': 5, 'name': 'Admin'},
                },
              },
              'face_registered': true,
            },
          });
        }
        return _jsonResponse({'status': true, 'data': []});
      });

      final apiClient = ApiClient(dio: dio);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '47',
                displayName: 'Niraj Rathod',
                email: 'nirajr@gmail.com',
              ),
            ),
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
            profileService: HrmsProfileService(apiClient: apiClient),
            awardsService: HrmsAwardsService(apiClient: apiClient),
            locationService: LocationService(
              inspectOverride: ({
                required bool requireAlways,
                required bool requireNotification,
                required bool requireBatteryUnrestricted,
              }) async =>
                  LocationGateResult.ready(),
            ),
            debugToolsOverride: false,
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AwardBannerSlider), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.byType(AnimatedContainer), findsNothing);

      expect(find.text('Staff Portal'), findsOneWidget);
      expect(find.text('Shift Duration'), findsOneWidget);
      expect(find.text('Face Check'), findsNothing);
      expect(find.text('Apply Leave'), findsOneWidget);
      expect(find.text('Expenses'), findsNWidgets(2));
      expect(find.text('Pay Slip'), findsOneWidget);
      expect(find.text('TIME & LEAVE'), findsOneWidget);
      expect(find.text('FINANCE & IDENTITY'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Attendance'), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byType(OmJayStitchBottomNav),
          matching: find.text('Attendance'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(OmJayStitchBottomNav),
          matching: find.text('Expenses'),
        ),
        findsOneWidget,
      );
      expect(find.text('Profile'), findsOneWidget);

      final subtitleRect = tester
          .getRect(find.text('EMP000047  •  LUCKY ENTERPRISE  •  Admin'));
      final shortcutsRect = tester.getRect(find.text('Apply Leave'));
      final bannerRect = tester.getRect(find.byType(AwardBannerSlider));
      final timeLeaveRect = tester.getRect(find.text('TIME & LEAVE'));
      expect(shortcutsRect.top, greaterThanOrEqualTo(subtitleRect.bottom));
      expect(bannerRect.top, greaterThanOrEqualTo(shortcutsRect.bottom));
      expect(bannerRect.bottom, lessThanOrEqualTo(timeLeaveRect.top));

      final bannerImages = tester.widgetList<Image>(find.byType(Image)).where(
            (w) =>
                w.image is NetworkImage &&
                (w.image as NetworkImage).url == certUrl,
          );
      expect(bannerImages, hasLength(1));
      expect(tester.takeException(), isNull);
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });

  testWidgets(
      'Staff HomeScreen hides banner when no award has certificate_url',
      (tester) async {
    tester.view.physicalSize = const Size(600, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          authService: AuthService(
            userOverride: const StaffUser(
              uid: '47',
              displayName: 'Niraj Rathod',
              email: 'nirajr@gmail.com',
            ),
          ),
          initialEmployee: Employee(
            id: '47',
            uid: '47',
            name: 'Niraj Rathod',
            email: 'nirajr@gmail.com',
            embeddings: const {
              'front': [0.1, 0.2],
            },
            registeredAt: DateTime(2026, 12, 26),
          ),
          initialHrmsProfile: HrmsProfile.fromJson({
            'user': {
              'id': 125,
              'name': 'Niraj Rathod',
              'email': 'nirajr@gmail.com',
              'status': 'active',
            },
            'face_registered': true,
          }),
          initialAwards: const [
            AwardItem(
              id: 3,
              certificateUrl: null,
              photoUrl: 'https://hrms.luckyenterprise.co/storage/media/p.png',
            ),
          ],
          debugToolsOverride: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AwardBannerSlider), findsNothing);
    expect(find.byType(PageView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AwardBannerSlider auto-slides, displays dots, and shows award information on tap',
      (tester) async {
    const url1 = 'https://hrms.luckyenterprise.co/storage/media/cert-1.png';
    const url2 = 'https://hrms.luckyenterprise.co/storage/media/cert-2.png';
    final pngBytes = _createValidPngBytes();
    debugNetworkImageHttpClientProvider =
        () => _FakeHttpClient(statusCode: 200, bodyBytes: pngBytes);

    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AwardBannerSlider(
              autoSlideInterval: Duration(seconds: 2),
              awards: [
                AwardItem(
                  id: 1,
                  certificateUrl: url1,
                  awardType: AwardType(id: 1, name: 'Star Performer'),
                  employee: AwardEmployee(id: 10, name: 'First Winner'),
                ),
                AwardItem(
                  id: 2,
                  certificateUrl: url2,
                  awardDate: '2026-12-26',
                  gift: 'trophy',
                  monetaryValue: null,
                  description: 'testing',
                  status: 'given',
                  awardType: AwardType(
                    id: 4,
                    name: 'Just for test',
                    description: 'Just for test',
                  ),
                  employee: AwardEmployee(
                    id: 47,
                    name: 'NIRAJ RATHOD',
                    email: 'NIRAJR@GMAIL.COM',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();

      expect(find.byType(AnimatedContainer), findsNWidgets(2));
      expect(
        tester.widgetList<Image>(find.byType(Image)).where(
              (w) =>
                  w.image is NetworkImage &&
                  (w.image as NetworkImage).url == url1,
            ),
        hasLength(1),
      );

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        tester.widgetList<Image>(find.byType(Image)).where(
              (w) =>
                  w.image is NetworkImage &&
                  (w.image as NetworkImage).url == url2,
            ),
        hasLength(1),
      );

      await tester.tap(find.byType(PageView));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Award Information'), findsOneWidget);
      expect(find.text('GIVEN'), findsOneWidget);
      expect(find.text('Just for test'), findsOneWidget);
      expect(find.text('NIRAJ RATHOD'), findsOneWidget);
      expect(find.text('NIRAJR@GMAIL.COM'), findsOneWidget);
      expect(find.text('26 Dec 2026'), findsOneWidget);
      expect(find.text('trophy'), findsOneWidget);
      expect(find.text('testing'), findsOneWidget);
      expect(find.text('Value :'), findsNothing);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });
}
