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
import 'package:omjaycargo/common_widget/omjay_drawer_widgets.dart';
import 'package:omjaycargo/data/controller/dashboard_controller.dart';
import 'package:omjaycargo/data/controller/user_controller.dart';
import 'package:omjaycargo/data/models/dashboard_model.dart';
import 'package:omjaycargo/data/models/login_model.dart';
import 'package:omjaycargo/data/repository/user_repository.dart';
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
import 'package:omjaycargo/staff/services/hrms_profile_service.dart';
import 'package:omjaycargo/staff/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestDashboardController extends DashboardController {
  final DashboardResponse responseToEmit;

  _TestDashboardController(this.responseToEmit);

  @override
  Future<void> dashboard(String customerId) async {
    dashBoardResponse.value = responseToEmit;
  }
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

Uint8List _createValidPngBytes() {
  final image = img.Image(width: 4, height: 4);
  return Uint8List.fromList(img.encodePng(image));
}

Future<void> _pumpDashboardWithResponse(
  WidgetTester tester,
  DashboardResponse response,
) async {
  tester.view.physicalSize = const Size(600, 915);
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
  Get.put<DashboardController>(_TestDashboardController(response));

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: const Dashboard(),
    ),
  );
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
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

  test('DashboardResponse parses company_name and company_logo and resolves URLs',
      () {
    const logoUrl =
        'https://luckyenterprise.co/public/assets/images/company_image/17023639623770.jpg';
    final response = DashboardResponse.fromJson({
      'result': true,
      'message': 'Count Fetched successfully',
      'data': {
        'Booking_Details': 45257,
        'Invoice': 57,
        'Outstanding_amt': 463781,
        'company_name': 'LUCKY ENTERPRISE',
        'company_logo': logoUrl,
      },
    });

    expect(response.result, isTrue);
    expect(response.message, 'Count Fetched successfully');
    expect(response.data?.bookingDetails, 45257);
    expect(response.data?.invoice, 57);
    expect(response.data?.outstandingAmt, 463781);
    expect(response.data?.companyName, 'LUCKY ENTERPRISE');
    expect(response.data?.companyLogo, logoUrl);
    expect(response.data?.resolvedCompanyLogoUrl, logoUrl);

    expect(
      DashBoardData(companyLogo: 'assets/images/company_image/test.jpg')
          .resolvedCompanyLogoUrl,
      'https://luckyenterprise.co/public/assets/images/company_image/test.jpg',
    );
    expect(
      DashBoardData(companyLogo: '/public/assets/images/company_image/test.jpg')
          .resolvedCompanyLogoUrl,
      'https://luckyenterprise.co/public/assets/images/company_image/test.jpg',
    );
    expect(DashBoardData(companyLogo: '').resolvedCompanyLogoUrl, isNull);
    expect(DashBoardData(companyLogo: 'null').resolvedCompanyLogoUrl, isNull);
    expect(DashBoardData(companyLogo: null).resolvedCompanyLogoUrl, isNull);
  });

  testWidgets('Dashboard displays network company_logo when available',
      (tester) async {
    const logoUrl =
        'https://luckyenterprise.co/public/assets/images/company_image/17023639623770.jpg';
    final pngBytes = _createValidPngBytes();
    debugNetworkImageHttpClientProvider =
        () => _FakeHttpClient(statusCode: 200, bodyBytes: pngBytes);
    try {
      await _pumpDashboardWithResponse(
        tester,
        DashboardResponse(
          result: true,
          message: 'Count Fetched successfully',
          data: DashBoardData(
            bookingDetails: 45257,
            invoice: 57,
            outstandingAmt: 463781,
            companyName: 'LUCKY ENTERPRISE',
            companyLogo: logoUrl,
          ),
        ),
      );

      final networkImages = tester.widgetList<Image>(find.byType(Image)).where(
            (widget) =>
                widget.image is NetworkImage &&
                (widget.image as NetworkImage).url == logoUrl,
          );
      expect(networkImages, hasLength(1));

      final fallbackAssetImages =
          tester.widgetList<Image>(find.byType(Image)).where(
                (widget) =>
                    widget.image is AssetImage &&
                    (widget.image as AssetImage).assetName ==
                        'assets/images/img_logo.png',
              );
      expect(fallbackAssetImages, isEmpty);

      tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final drawerLogoFinder = find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(OmJayDrawerLogo),
      );
      expect(drawerLogoFinder, findsOneWidget);
      final drawerNetworkImages = tester
          .widgetList<Image>(
            find.descendant(of: drawerLogoFinder, matching: find.byType(Image)),
          )
          .where(
            (widget) =>
                widget.image is NetworkImage &&
                (widget.image as NetworkImage).url == logoUrl,
          );
      expect(drawerNetworkImages, hasLength(1));
      expect(tester.takeException(), isNull);
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });

  testWidgets('Dashboard falls back to default asset logo when company_logo fails',
      (tester) async {
    const logoUrl =
        'https://luckyenterprise.co/public/assets/images/company_image/missing.jpg';
    debugNetworkImageHttpClientProvider =
        () => _FakeHttpClient(statusCode: 404, bodyBytes: Uint8List(0));
    try {
      await _pumpDashboardWithResponse(
        tester,
        DashboardResponse(
          result: true,
          message: 'Count Fetched successfully',
          data: DashBoardData(
            bookingDetails: 45257,
            invoice: 57,
            outstandingAmt: 463781,
            companyName: 'LUCKY ENTERPRISE',
            companyLogo: logoUrl,
          ),
        ),
      );

      final fallbackAssetImages =
          tester.widgetList<Image>(find.byType(Image)).where(
                (widget) =>
                    widget.image is AssetImage &&
                    (widget.image as AssetImage).assetName ==
                        'assets/images/img_logo.png',
              );
      expect(fallbackAssetImages, hasLength(1));
      expect(tester.takeException(), isNull);
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });

  testWidgets('Dashboard shows default asset logo when company_logo is null',
      (tester) async {
    await _pumpDashboardWithResponse(
      tester,
      DashboardResponse(
        result: true,
        message: 'Count Fetched successfully',
        data: DashBoardData(
          bookingDetails: 45257,
          invoice: 57,
          outstandingAmt: 463781,
        ),
      ),
    );

    final fallbackAssetImages =
        tester.widgetList<Image>(find.byType(Image)).where(
              (widget) =>
                  widget.image is AssetImage &&
                  (widget.image as AssetImage).assetName ==
                      'assets/images/img_logo.png',
            );
    expect(fallbackAssetImages, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  test('LoginResponse parses company_logo and UserController persists/clears it',
      () async {
    const logoUrl =
        'https://luckyenterprise.co/public/assets/images/company_image/shilpa.jpg';
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();

    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({
          'result': true,
          'message': 'Login successful',
          'data': {
            'id': 25,
            'customer_name': 'SHILPA ENTERPRISE',
            'email': 'SHILPA@GMAIL.COM',
            'mobile_no': '8866371017',
            'account_code': 'S25',
            'type': 'customer',
            'token': 'jwt-token',
            'company_name': 'LUCKY ENTERPRISE',
            'company_logo': logoUrl,
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });

    final apiClient = ApiClient(dio: dio);
    final controller = UserController(
      repository: UserRepository(apiClient: apiClient),
      profileService: HrmsProfileService(apiClient: apiClient),
    );

    final parsed = LoginResponse.fromJson({
      'result': true,
      'message': 'ok',
      'data': {
        'id': 25,
        'company_name': 'LUCKY ENTERPRISE',
        'company_logo': logoUrl,
      },
    });
    expect(parsed.data?.companyName, 'LUCKY ENTERPRISE');
    expect(parsed.data?.companyLogo, logoUrl);

    await controller.login('shilpa@gmail.com', 'secret');
    expect(PreferenceManager.getCompanyLogo(), logoUrl);

    await AuthService().signOut();
    expect(PreferenceManager.getCompanyLogo(), isEmpty);
  });

  testWidgets('Staff HomeScreen drawer renders company_logo from login/profile',
      (tester) async {
    const logoUrl =
        'https://luckyenterprise.co/public/assets/images/company_image/staff_brand.jpg';
    final pngBytes = _createValidPngBytes();
    debugNetworkImageHttpClientProvider =
        () => _FakeHttpClient(statusCode: 200, bodyBytes: pngBytes);
    try {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await PreferenceManager.init();
      await PreferenceManager.setCompanyLogo(logoUrl);

      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter(
        (options) async => ResponseBody.fromString(
          jsonEncode({'status': true, 'data': []}),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      final apiClient = ApiClient(dio: dio);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Test Staff',
                email: 'staff@gmail.com',
              ),
            ),
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
            profileService: HrmsProfileService(apiClient: apiClient),
            initialEmployee: Employee(
              id: '107',
              uid: '107',
              name: 'Test Staff',
              email: 'staff@gmail.com',
              embeddings: const {
                'front': [0.1, 0.2],
              },
              registeredAt: DateTime(2026, 1, 1),
            ),
            initialHrmsProfile: HrmsProfile.fromJson({
              'user': {
                'id': 125,
                'name': 'Test Staff',
                'email': 'staff@gmail.com',
                'status': 'active',
              },
              'face_registered': true,
            }),
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final drawerLogoFinder = find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(OmJayDrawerLogo),
      );
      expect(drawerLogoFinder, findsOneWidget);
      final drawerNetworkImages = tester
          .widgetList<Image>(
            find.descendant(of: drawerLogoFinder, matching: find.byType(Image)),
          )
          .where(
            (widget) =>
                widget.image is NetworkImage &&
                (widget.image as NetworkImage).url == logoUrl,
          );
      expect(drawerNetworkImages, hasLength(1));
      expect(tester.takeException(), isNull);
    } finally {
      debugNetworkImageHttpClientProvider = null;
    }
  });
}
