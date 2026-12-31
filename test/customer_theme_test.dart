import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData;
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/customer_ui.dart';
import 'package:omjaycargo/data/controller/booking_details_controller.dart';
import 'package:omjaycargo/data/controller/complain_controller.dart';
import 'package:omjaycargo/data/controller/dashboard_controller.dart';
import 'package:omjaycargo/data/controller/service_availbility_controller.dart';
import 'package:omjaycargo/data/models/complain_models.dart';
import 'package:omjaycargo/data/models/dashboard_model.dart';
import 'package:omjaycargo/data/repository/app_setting_repository.dart';
import 'package:omjaycargo/data/repository/barcode_repository.dart';
import 'package:omjaycargo/data/repository/complain_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/main.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/account_lenger.dart';
import 'package:omjaycargo/screen/complain.dart';
import 'package:omjaycargo/screen/complain_chat_screen.dart';
import 'package:omjaycargo/screen/complain_history.dart';
import 'package:omjaycargo/screen/counter_booking_details.dart';
import 'package:omjaycargo/screen/counter_booking_list.dart';
import 'package:omjaycargo/screen/credit_bill_list.dart';
import 'package:omjaycargo/screen/dashboard.dart';
import 'package:omjaycargo/screen/force_update_screen.dart';
import 'package:omjaycargo/screen/login.dart';
import 'package:omjaycargo/screen/my_profile_screen.dart';
import 'package:omjaycargo/screen/rate_calculator.dart';
import 'package:omjaycargo/screen/service_availibility.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubDashboardController extends DashboardController {
  @override
  Future<void> dashboard(String customerId) async {
    dashBoardResponse.value = DashboardResponse(
      result: true,
      message: 'ok',
      data: DashBoardData(
        bookingDetails: 10,
        invoice: 5,
        outstandingAmt: 2500,
      ),
    );
  }
}

class _StubBookingController extends CounterBookingDetailsController {
  @override
  Future<void> bookingDetails(
    String customerId, {
    String? startDate,
    String? toDate,
    String? search,
    bool isLoadMore = false,
  }) async {}
}

class _StubServiceAvailbilityController extends ServiceAvailbilityController {
  @override
  Future<void> serviceAvailbility(String customerId, String pinCode) async {}
}

class _StubDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubDioAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonOk(Map<String, dynamic> payload) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({'Token': 'test-token'});
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('MyApp configures Blue, White, and Black Material theme',
      (tester) async {
    await tester.pumpWidget(const MyApp());
    // Clear the 3s splash timer so no pending timer remains after test exit.
    await tester.pump(const Duration(seconds: 4));

    final app = tester.widget<GetMaterialApp>(find.byType(GetMaterialApp));
    final theme = app.theme!;
    expect(theme.colorScheme.primary, CustomerColors.primaryBlue);
    expect(theme.colorScheme.secondary, CustomerColors.black);
    expect(theme.colorScheme.surface, CustomerColors.white);
    expect(theme.appBarTheme.backgroundColor, CustomerColors.black);
    expect(theme.appBarTheme.foregroundColor, CustomerColors.white);
    expect(theme.scaffoldBackgroundColor, CustomerColors.white);
  });

  testWidgets('LoginScreen preserves its original layout and red styling',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const LoginScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final emailIcon = tester.widget<Icon>(find.byIcon(Icons.email_outlined));
    expect(emailIcon.color, Colors.red);

    final keyIcon = tester.widget<Icon>(find.byIcon(Icons.key));
    expect(keyIcon.color, Colors.red);

    final loginBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Login'),
    );
    expect(loginBtn.style?.backgroundColor?.resolve({}), Colors.red);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard uses Black AppBar, White canvas, and Blue accents',
      (tester) async {
    tester.view.physicalSize = const Size(600, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await PreferenceManager.setIsUserLoggedIn(true);
    await PreferenceManager.setUserId(16);
    await PreferenceManager.setFirstName('OMJAY CUSTOMER');
    await PreferenceManager.setAgentCode('C16');
    Get.put<DashboardController>(_StubDashboardController());

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Dashboard(),
      ),
    );
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, CustomerColors.black);
    expect(appBar.foregroundColor, CustomerColors.white);

    expect(find.byType(CustomerIconBox), findsNWidgets(2));

    final buttons = tester
        .widgetList<DashboardButton>(find.byType(DashboardButton))
        .toList();
    expect(buttons, hasLength(6));
    expect(buttons[0].color, CustomerColors.primaryBlue);
    expect(buttons[3].color, CustomerColors.accentBlue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ForceUpdateScreen uses Blue and White gradient without pink',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ForceUpdateScreen(
          versionInfo: AppVersionCheckResult(
            requiresForceUpdate: true,
            installedVersionCode: 1,
            installedVersionName: '1.0.0',
            packageName: 'com.omjaycargo.android',
            latestVersionCode: 2,
            latestVersionName: '2.0.0',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final updateBtn = tester.widget<ElevatedButton>(
      find.byType(ElevatedButton),
    );
    expect(
      updateBtn.style?.backgroundColor?.resolve({}),
      CustomerColors.primaryBlue,
    );
    final updateIcon = tester.widget<Icon>(
      find.byIcon(Icons.system_update_rounded),
    );
    expect(updateIcon.color, CustomerColors.primaryBlue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ComplainHistory and ComplainChatScreen render Blue/White/Black bubbles and FAB',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await PreferenceManager.setUserId(16);
    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _StubDioAdapter((options) async {
      if (options.path.contains('message_chat_list')) {
        return _jsonOk({
          'result': true,
          'message': 'ok',
          'data': [
            {'sender': 16, 'message': 'Customer msg'},
            {'sender': null, 'message': 'Support reply'},
          ],
        });
      }
      return _jsonOk({
        'result': true,
        'message': 'ok',
        'data': [
          {
            'id': 1,
            'complain_no': '1001',
            'barcode': 'B1001',
            'status': 'open',
          },
        ],
      });
    });

    final apiClient = ApiClient(dio: dio);
    final controller = ComplainController(
      barcodeRepository: BarcodeRepository(apiClient: apiClient),
      complainRepository: ComplainRepository(apiClient: apiClient),
      customerIdProvider: () => '16',
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: ComplainHistory(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    final fab = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(fab.backgroundColor, CustomerColors.primaryBlue);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: ComplainChatScreen(
          complain: const ComplainHistoryItem(id: 1),
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final myBubble = tester.widget<Container>(
      find.ancestor(
        of: find.text('Customer msg'),
        matching: find.byType(Container),
      ).first,
    );
    expect(
      (myBubble.decoration! as BoxDecoration).color,
      CustomerColors.primaryBlue,
    );

    final replyBubble = tester.widget<Container>(
      find.ancestor(
        of: find.text('Support reply'),
        matching: find.byType(Container),
      ).first,
    );
    expect(
      (replyBubble.decoration! as BoxDecoration).color,
      CustomerColors.softBlueTint,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Customer sub-screens build cleanly with Black AppBar & off-white scaffold',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final screens = <Widget>[
      const MyProfileScreen(
        nameOverride: 'Test',
        phoneOverride: '9999999999',
        emailOverride: 'test@example.com',
      ),
      const AccountLedgerScreen(),
      const CounterBookingDetails(),
      const CounterBookingList(),
      const CreditBillList(),
      const RateCalculator(),
      const ServiceAvailibilityScreen(),
      const ComplainScreen(),
    ];

    for (final screen in screens) {
      Get.reset();
      Get.put<CounterBookingDetailsController>(_StubBookingController());
      Get.put<ServiceAvailbilityController>(_StubServiceAvailbilityController());
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.delegate.supportedLocales,
          home: screen,
        ),
      );
      await tester.pump();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.backgroundColor, CustomerColors.scaffoldBg);
      final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
      expect(appBar.backgroundColor, CustomerColors.black);
      expect(appBar.foregroundColor, CustomerColors.white);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Unexpected exception on ${screen.runtimeType}',
      );
    }
  });
}
