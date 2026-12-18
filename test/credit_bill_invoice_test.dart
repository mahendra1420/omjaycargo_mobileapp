import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:omjaycargo/data/controller/credit_bill_controller.dart';
import 'package:omjaycargo/data/repository/credit_bill_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/credit_bill_list.dart';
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

Map<String, dynamic> _sampleInvoiceListPayload() => {
      'result': true,
      'message': 'Data Get Successfully',
      'data': [
        {
          'id': 93,
          'customer_id': 16,
          'customer_name': 'GENIUS ORTHO PVT LTD',
          'bill_no': 59,
          'bill_date': '2022-05-01',
          'start_date': '2022-05-01',
          'end_date': '2022-05-01',
          'sub_total_1': 220159.06,
          'fuel_surcharge_amt': 52838.17,
          'sub_total_2': 272997.22,
          'SGST': 24569.75,
          'CGST': 24569.75,
          'IGST': 0,
          'total_amt': 322137,
          'bill_adjusted': 1,
          'pdf_url': 'https://luckyenterprise.co/public/pdf/93.pdf',
        },
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'Token': 'test-token'});
  });

  tearDown(() {
    Get.reset();
  });

  test(
      'CreditBillRepository sends form-urlencoded list request and POST credit_bill_invoice/{id} matching old APK',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await PreferenceManager.setAccessToken('test-token');

    final requests = <({RequestOptions options, String body})>[];
    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      requests.add((options: options, body: bodyText));
      if (options.path.contains('credit_bill_invoice')) {
        return _jsonResponse({
          'result': true,
          'message': 'Data Get Successfully',
          'data': {
            'url': 'https://luckyenterprise.co/public/pdf/invoice-93.pdf',
          },
        });
      }
      return _jsonResponse(_sampleInvoiceListPayload());
    });

    final repo = CreditBillRepository(apiClient: ApiClient(dio: dio));
    final listRes = await repo.creditBillList('16');
    final invoiceRes = await repo.getCreditBillInvoice(93);

    expect(listRes.result, isTrue);
    expect(listRes.data, hasLength(1));
    expect(listRes.data!.first.id, 93);
    expect(listRes.data!.first.billNo, 59);
    expect(
      listRes.data!.first.pdfUrl,
      'https://luckyenterprise.co/public/pdf/93.pdf',
    );

    expect(invoiceRes.result, isTrue);
    expect(
      invoiceRes.url,
      'https://luckyenterprise.co/public/pdf/invoice-93.pdf',
    );

    expect(requests[0].options.path, AppUrl.creditBillList);
    expect(requests[0].options.contentType, Headers.formUrlEncodedContentType);
    expect(requests[0].options.headers['Authorization'], 'Bearer test-token');
    expect(
      requests[0].body,
      'customer_id=16&start_date=&from_date=&bill_no=&page_no=1',
    );

    expect(requests[1].options.path, '${AppUrl.creditBillInvoice}/93');
    expect(requests[1].options.method, 'POST');
    expect(requests[1].options.headers['Authorization'], 'Bearer test-token');
    expect(requests[1].body, isEmpty);
  });

  testWidgets(
      'CreditBillList fetches credit_bill_invoice/{id} on tap and opens generated invoice-93.pdf instead of stale 93.pdf',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await PreferenceManager.setUserId(16);
    await PreferenceManager.setAccessToken('test-token');

    final paths = <String>[];
    String? openedUrl;

    final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
    dio.httpClientAdapter = _MockDioAdapter((options, _) async {
      paths.add(options.path);
      if (options.path.contains('credit_bill_invoice/93')) {
        return _jsonResponse({
          'result': true,
          'message': 'Data Get Successfully',
          'data': {
            'url': 'https://luckyenterprise.co/public/pdf/invoice-93.pdf',
          },
        });
      }
      return _jsonResponse(_sampleInvoiceListPayload());
    });

    final repo = CreditBillRepository(apiClient: ApiClient(dio: dio));
    final controller = CreditBillController(repository: repo);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: CreditBillList(
          controller: controller,
          openPdfOverride: (_, url) async {
            openedUrl = url;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('59'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.copy));
    await tester.pumpAndSettle();

    expect(paths.any((p) => p.endsWith('/credit_bill_invoice/93')), isTrue);
    expect(openedUrl, 'https://luckyenterprise.co/public/pdf/invoice-93.pdf');
    expect(tester.takeException(), isNull);
  });
}
