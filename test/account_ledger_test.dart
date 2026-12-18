import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/data/controller/acount_ledger_contoller.dart';
import 'package:omjaycargo/data/repository/account_ledger_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/helpers/helper.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/account_lenger.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(
    RequestOptions options,
    String bodyText,
  ) handler;

  _MockDioAdapter(this.handler);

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
    return handler(options, utf8.decode(chunks));
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> payload) {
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

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'Token': 'test-token'});
  });

  tearDown(() {
    Get.reset();
  });

  test(
      'AccountLedgerRepository converts dd-MM-yyyy to yyyy-MM-dd and sends form-urlencoded matching old APK',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await PreferenceManager.setAccessToken('test-token');

    RequestOptions? captured;
    String? capturedRawBody;
    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      captured = options;
      capturedRawBody = bodyText;
      return _jsonResponse({
        'result': true,
        'message': 'Data Get Successfully',
        'data': {'url': 'https://luckyenterprise.co/public/pdf/new.pdf'},
      });
    });

    final repo = AccountLedgerRepository(apiClient: ApiClient(dio: dio));
    final res = await repo.accountLedger('16', '13-12-2026', '18-12-2026');

    expect(res.result, isTrue);
    expect(res.data?.url, 'https://luckyenterprise.co/public/pdf/new.pdf');
    expect(captured, isNotNull);
    expect(captured!.path, AppUrl.accountLedger);
    expect(captured!.contentType, Headers.formUrlEncodedContentType);
    expect(
      capturedRawBody,
      'customer_id=16&from_date=2026-12-13&to_date=2026-12-18',
    );
  });

  testWidgets(
      'AccountLedgerScreen shows dd-MM-yyyy in UI, sends yyyy-MM-dd form-urlencoded on submit, and guards inverted range',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await PreferenceManager.setUserId(16);
    await PreferenceManager.setAccessToken('test-token');

    RequestOptions? captured;
    String? capturedRawBody;
    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      captured = options;
      capturedRawBody = bodyText;
      return _jsonResponse({
        'result': true,
        'message': 'Data Get Successfully',
        'data': null,
      });
    });

    final repo = AccountLedgerRepository(apiClient: ApiClient(dio: dio));
    Get.put<AccountLedgerController>(
      AccountLedgerController(repository: repo),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const AccountLedgerScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await initializeDateFormatting();
    final now = DateTime.now();
    final startDisplay = DateFormat('dd-MM-yyyy').format(
      DateTime(now.year, now.month, 13),
    );
    final endDisplay = DateFormat('dd-MM-yyyy').format(
      DateTime(now.year, now.month, 18),
    );
    final expectedApiFrom = DateFormat('yyyy-MM-dd').format(
      DateTime(now.year, now.month, 13),
    );
    final expectedApiTo = DateFormat('yyyy-MM-dd').format(
      DateTime(now.year, now.month, 18),
    );

    // Inverted range: Start Date = 18, End Date = 13 -> should show validation message and skip API
    await tester.tap(find.byType(TextFormField).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('18'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextFormField).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('13'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SUBMIT'));
    await tester.pumpAndSettle();

    expect(find.text('Start date cannot be after end date'), findsOneWidget);
    expect(captured, isNull);

    // Valid range: Start Date = 13, End Date = 18 -> UI shows dd-MM-yyyy, API receives yyyy-MM-dd
    await tester.tap(find.byType(TextFormField).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('13'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextFormField).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('18'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text(startDisplay), findsOneWidget);
    expect(find.text(endDisplay), findsOneWidget);

    await tester.tap(find.text('SUBMIT'));
    await tester.pumpAndSettle();

    expect(captured, isNotNull);
    expect(captured!.contentType, Headers.formUrlEncodedContentType);
    expect(
      capturedRawBody,
      'customer_id=16&from_date=$expectedApiFrom&to_date=$expectedApiTo',
    );
    expect(tester.takeException(), isNull);
  });

  test('Helper.appendCacheBuster adds unique timestamp query param for static PDFs',
      () {
    final busted = Helper.appendCacheBuster(
      'https://luckyenterprise.co/public/pdf/new.pdf',
      timestampMillis: 1797585276881,
    );
    expect(
      busted,
      'https://luckyenterprise.co/public/pdf/new.pdf?v=1797585276881',
    );

    final withExistingParam = Helper.appendCacheBuster(
      'https://luckyenterprise.co/public/pdf/new.pdf?lang=en',
      timestampMillis: 12345,
    );
    expect(
      withExistingParam,
      'https://luckyenterprise.co/public/pdf/new.pdf?lang=en&v=12345',
    );
  });
}
