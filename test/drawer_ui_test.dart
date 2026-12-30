import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:omjaycargo/common_widget/omjay_drawer_widgets.dart';
import 'package:omjaycargo/data/controller/dashboard_controller.dart';
import 'package:omjaycargo/data/models/dashboard_model.dart';
import 'package:omjaycargo/data/repository/user_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/dashboard.dart';
import 'package:omjaycargo/screen/login.dart';
import 'package:omjaycargo/screen/my_profile_screen.dart';
import 'package:omjaycargo/staff/screens/home_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/firestore_service.dart';
import 'package:omjaycargo/staff/services/hrms_profile_service.dart';
import 'package:omjaycargo/staff/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDashboardController extends DashboardController {
  @override
  Future<void> dashboard(String customerId) async {
    dashBoardResponse.value = DashboardResponse(
      result: true,
      message: 'Fetched successfully',
      data: DashBoardData(
        bookingDetails: 12,
        invoice: 4,
        outstandingAmt: 1758,
      ),
    );
  }
}

class _MockDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  final void Function(RequestOptions options, String bodyText)? onBody;

  _MockDioAdapter(this.handler, {this.onBody});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final chunks = <int>[];
    if (requestStream != null) {
      await for (final part in requestStream) {
        chunks.addAll(part);
      }
    }
    onBody?.call(options, utf8.decode(chunks));
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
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

Map<String, dynamic> _sampleProfilePayload() => {
      'status': true,
      'data': {
        'user': {
          'id': 125,
          'name': 'Test',
          'email': 'test211@gmail.com',
          'slug': 'test-1',
          'lang': 'en',
          'type': 'company',
          'status': 'active',
          'employee': {
            'id': 137,
            'employee_id': 'EMP000137',
            'phone': '9876543210',
            'user_id': 125,
            'source_staff_id': 107,
            'branch': {'id': 2, 'name': 'LUCKY ENTERPRISE'},
            'department': {'id': 5, 'name': 'Admin'},
          },
        },
        'face_registered': false,
        'basic_information': {
          'full_name': 'Test',
          'employee_id': 'EMP000137',
          'email': 'test211@gmail.com',
          'phone_number': '9876543210',
          'employee_code': 'EMP000137',
        },
        'employment_details': {
          'branch': 'LUCKY ENTERPRISE',
          'department': 'Admin',
        },
      },
    };

void main() {
  tearDown(() {
    Get.reset();
  });

  testWidgets('Customer Dashboard drawer matches target layout without overflow',
      (tester) async {
    // Use 600x915 so Dashboard body Ahem text does not overflow unrelated rows,
    // while Material Drawer stays 304px wide.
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
      PreferenceManager.setUserId(101),
      PreferenceManager.setFirstName('GENIUS ORTHO PVT LTD'),
      PreferenceManager.setPhoneNumber('8866000042'),
      PreferenceManager.setEmail('GENIUS@GMAIL.COM'),
      PreferenceManager.setAgentCode('AGN001'),
    ]);
    Get.put<DashboardController>(_FakeDashboardController());

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Dashboard(),
      ),
    );
    await tester.pumpAndSettle();

    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();

    final drawer = find.byType(Drawer);
    expect(find.descendant(of: drawer, matching: find.byType(OmJayDrawerLogo)), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.byType(OmJayDrawerInfoRow)), findsNWidgets(3));
    expect(find.descendant(of: drawer, matching: find.byType(OmJayDrawerMenuButton)), findsNWidgets(4));
    expect(find.descendant(of: drawer, matching: find.byType(OmJayDrawerFooter)), findsOneWidget);

    expect(find.descendant(of: drawer, matching: find.text('Name :')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('GENIUS ORTHO PVT LTD')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Phone :')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('8866000042')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Email :')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('GENIUS@GMAIL.COM')), findsOneWidget);

    expect(find.descendant(of: drawer, matching: find.text('My Profile')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Share')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Rate')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Log Out')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Staff HomeScreen drawer uses shared OmJay styling without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options) async {
      if (options.path.contains('/face-data/')) {
        return _jsonResponse({
          'status': true,
          'data': {
            'id': 2,
            'user_id': 107,
            'embeddings': <String, dynamic>{},
          },
        });
      }
      if (options.path.contains('/attendance/history/')) {
        return _jsonResponse({'status': true, 'data': []});
      }
      if (options.path.contains('/profile')) {
        return _jsonResponse(_sampleProfilePayload());
      }
      return _jsonResponse({'status': true, 'data': []});
    });
    final apiClient = ApiClient(dio: dio);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          authService: AuthService(
            userOverride: const StaffUser(
              uid: '107',
              displayName: 'Test',
              email: 'test211@gmail.com',
            ),
          ),
          firestoreService: FirestoreService(
            apiClient: apiClient,
            storage: StorageService(),
          ),
          profileService: HrmsProfileService(apiClient: apiClient),
          debugToolsOverride: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();

    final drawer = find.byType(Drawer);
    expect(drawer, findsOneWidget);
    expect(
      find.descendant(of: drawer, matching: find.byTooltip('Close menu')),
      findsOneWidget,
    );

    expect(find.descendant(of: drawer, matching: find.text('Name')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Staff ID')), findsOneWidget);
    expect(
      find.descendant(of: drawer, matching: find.text('EMP000137')),
      findsNWidgets(2),
    );
    expect(find.descendant(of: drawer, matching: find.text('Branch')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('LUCKY ENTERPRISE')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Department')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Admin')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Phone')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('9876543210')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Email')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('test211@gmail.com')), findsOneWidget);

    expect(find.descendant(of: drawer, matching: find.text('Attendance History')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Leave & Leave History')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Personal Expenses')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Payslips')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('My Profile & Face Data')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('Log Out')), findsOneWidget);
    expect(
      find.descendant(of: drawer, matching: find.byIcon(Icons.chevron_right)),
      findsNWidgets(6),
    );
    await tester.tap(
      find.descendant(of: drawer, matching: find.byTooltip('Close menu')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Customer Drawer My Profile opens MyProfileScreen matching design and validates password fields',
      (tester) async {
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
      PreferenceManager.setPhoneNumber('8866000042'),
      PreferenceManager.setEmail('GENIUS@GMAIL.COM'),
      PreferenceManager.setAgentCode('AGN001'),
    ]);
    Get.put<DashboardController>(_FakeDashboardController());

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Dashboard(),
      ),
    );
    await tester.pumpAndSettle();

    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(MyProfileScreen), findsOneWidget);
    expect(find.text('My Profile'), findsOneWidget);
    expect(find.text('GENIUS ORTHO PVT LTD'), findsOneWidget);
    expect(find.text('8866000042'), findsOneWidget);
    expect(find.text('GENIUS@GMAIL.COM'), findsOneWidget);
    expect(find.text('password'), findsOneWidget);
    expect(find.text('Confirm Password'), findsOneWidget);
    expect(find.text('CHANGE PASSWORD'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Enter Password'),
      'secret123',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Enter Confirm Password'),
      'different',
    );
    final changeBtn = find.text('CHANGE PASSWORD');
    await tester.ensureVisible(changeBtn);
    await tester.tap(changeBtn);
    await tester.pumpAndSettle();
    expect(
      find.text('Password and confirm password do not match'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Customer Drawer Share, Rate, and Log Out trigger share text, Play Store URI, and LoginScreen with Logout successfully',
      (tester) async {
    tester.view.physicalSize = const Size(600, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    FlutterSecureStorage.setMockInitialValues({'Token': 'test-token'});
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await Future.wait<void>([
      PreferenceManager.setIsUserLoggedIn(true),
      PreferenceManager.setUserId(16),
      PreferenceManager.setFirstName('GENIUS ORTHO PVT LTD'),
      PreferenceManager.setPhoneNumber('8866000042'),
      PreferenceManager.setEmail('GENIUS@GMAIL.COM'),
      PreferenceManager.setAgentCode('AGN001'),
    ]);
    Get.put<DashboardController>(_FakeDashboardController());

    String? sharedText;
    final storeUris = <Uri>[];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: Dashboard(
          shareTextOverride: (text) async {
            sharedText = text;
          },
          rateUrlLauncherOverride: (uri) async {
            storeUris.add(uri);
            // Return false on market:// to verify Play Store HTTPS fallback too.
            return uri.scheme == 'https';
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap Share
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(
      sharedText,
      'Let me recommend you this application\n\nhttps://play.google.com/store/apps/details?id=com.omjaycargo.android',
    );

    // Tap Rate
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rate'));
    await tester.pumpAndSettle();
    expect(storeUris, hasLength(2));
    expect(
      storeUris[0].toString(),
      'market://details?id=com.omjaycargo.android',
    );
    expect(
      storeUris[1].toString(),
      'https://play.google.com/store/apps/details?id=com.omjaycargo.android',
    );

    // Tap Log Out -> cancel with No first
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log Out'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm Logout'), findsOneWidget);
    expect(find.text('Are you sure you want to log out?'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);

    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.byType(Dashboard), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);

    // Tap Log Out -> confirm with Yes
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Logout successfully'), findsOneWidget);
    expect(PreferenceManager.getIsUserLoggedIn(), isFalse);
    expect(PreferenceManager.getUserId(), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MyProfileScreen calls POST /customer/change_password with form-urlencoded customer_id, password, c_password',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({'Token': 'test-token'});
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await Future.wait<void>([
      PreferenceManager.setUserId(16),
      PreferenceManager.setFirstName('GENIUS ORTHO PVT LTD'),
      PreferenceManager.setPhoneNumber('8866000042'),
      PreferenceManager.setEmail('GENIUS@GMAIL.COM'),
    ]);

    RequestOptions? capturedOptions;
    String? capturedBody;
    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter(
      (options) async => _jsonResponse({
        'result': 'true',
        'message': 'Password changed successfully.',
        'data': <String, dynamic>{},
      }),
      onBody: (options, bodyText) {
        capturedOptions = options;
        capturedBody = bodyText;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MyProfileScreen(
          userRepository: UserRepository(apiClient: ApiClient(dio: dio)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Enter Password'),
      '123456789',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Enter Confirm Password'),
      '123456789',
    );
    final changeBtn = find.text('CHANGE PASSWORD');
    await tester.ensureVisible(changeBtn);
    await tester.tap(changeBtn);
    await tester.pumpAndSettle();

    expect(capturedOptions, isNotNull);
    expect(capturedOptions!.path, AppUrl.changePassword);
    expect(capturedOptions!.contentType, Headers.formUrlEncodedContentType);
    expect(capturedOptions!.headers['Authorization'], 'Bearer test-token');
    expect(
      capturedBody,
      'customer_id=16&password=123456789&c_password=123456789',
    );
    expect(find.text('Password changed successfully.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
