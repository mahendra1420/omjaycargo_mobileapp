import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:omjaycargo/data/controller/complain_controller.dart';
import 'package:omjaycargo/data/repository/barcode_repository.dart';
import 'package:omjaycargo/data/repository/complain_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/helpers/screen_constant.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/complain.dart';
import 'package:omjaycargo/screen/complain_chat_screen.dart';
import 'package:omjaycargo/screen/complain_history.dart';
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
    return handler(options, utf8.decode(chunks, allowMalformed: true));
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

Map<String, dynamic> _sampleCategoryPayload() => {
      'result': true,
      'message': 'Data Get Successfully',
      'data': [
        {
          'id': 4,
          'title': 'DELIVERY ISSUE',
          'description': 'DELIVERY RELATED COMPLAINT',
          'complain_name': 'ISSUE WITH COMPLAIN',
        },
        {
          'id': 6,
          'title': 'PROOF OF DELIVERY',
          'description': '.',
          'complain_name': 'NOTIFY/MODIFY',
        },
      ],
    };

Map<String, dynamic> _sampleSubCategoryPayload() => {
      'result': true,
      'message': 'Data Get Successfully',
      'data': [
        {
          'id': 4,
          'category_name': 'DELIVERY ISSUE',
          'sub_category_name': 'MULTIPLE PIECE SHIPMENT RELATED',
          'description': null,
        },
        {
          'id': 5,
          'category_name': 'DELIVERY ISSUE',
          'sub_category_name': 'OUT FOR DELIVERY FAILED',
          'description': null,
        },
      ],
    };

Map<String, dynamic> _sampleBarcodePayload() => {
      'result': true,
      'message': 'Data Get Successfully',
      'data': [
        {
          'id': 1355,
          'state_name': 'GUJARAT',
          'city_name': 'RAJKOT',
          'barcode': 'D22324069',
          'status': 'not_used',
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
      'BarcodeRepository posts to /customer/barcode?search=D22324069 with bearer token and parses items',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();

    RequestOptions? captured;
    String? capturedBody;
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      captured = options;
      capturedBody = bodyText;
      return _jsonResponse(_sampleBarcodePayload());
    });

    final repo = BarcodeRepository(apiClient: ApiClient(dio: dio));
    final res = await repo.searchBarcode('D22324069');

    expect(res.result, isTrue);
    expect(res.data, hasLength(1));
    expect(res.data.first.id, 1355);
    expect(res.data.first.stateName, 'GUJARAT');
    expect(res.data.first.cityName, 'RAJKOT');
    expect(res.data.first.barcode, 'D22324069');
    expect(res.data.first.status, 'not_used');

    expect(captured, isNotNull);
    expect(captured!.method, 'POST');
    expect(
      captured!.uri.toString(),
      'https://luckyenterprise.co/public/api/customer/barcode?search=D22324069',
    );
    expect(captured!.contentType, Headers.jsonContentType);
    expect(captured!.headers['Accept'], 'application/json');
    expect(captured!.headers['Authorization'], 'Bearer test-token');
    expect(capturedBody, '');
  });

  test(
      'ComplainRepository sends form-urlencoded category and sub-category requests matching curl',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();

    final requests = <({RequestOptions options, String body})>[];
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      requests.add((options: options, body: bodyText));
      if (options.path.contains('complain_sub_category')) {
        return _jsonResponse(_sampleSubCategoryPayload());
      }
      return _jsonResponse(_sampleCategoryPayload());
    });

    final repo = ComplainRepository(apiClient: ApiClient(dio: dio));

    final catRes = await repo.getCategories(customerId: '16', search: 'g');
    expect(catRes.result, isTrue);
    expect(catRes.data.first.title, 'DELIVERY ISSUE');
    expect(catRes.data.first.complainName, 'ISSUE WITH COMPLAIN');

    final subRes = await repo.getSubCategories(
      customerId: '16',
      categoryName: 'DELIVERY ISSUE',
      search: 'a',
    );
    expect(subRes.result, isTrue);
    expect(subRes.data, hasLength(2));
    expect(subRes.data[0].subCategoryName, 'MULTIPLE PIECE SHIPMENT RELATED');
    expect(subRes.data[1].subCategoryName, 'OUT FOR DELIVERY FAILED');

    expect(requests, hasLength(2));
    expect(requests[0].options.path, AppUrl.complainCategory);
    expect(
      requests[0].options.contentType,
      Headers.formUrlEncodedContentType,
    );
    expect(requests[0].body, 'customer_id=16&search=g');

    expect(requests[1].options.path, AppUrl.complainSubCategory);
    expect(
      requests[1].options.contentType,
      Headers.formUrlEncodedContentType,
    );
    expect(
      requests[1].body,
      'customer_id=16&category_name=DELIVERY+ISSUE&search=a',
    );
  });

  testWidgets(
      'ComplainScreen flows Type -> Category -> Sub Category -> Barcode using live API dialogs',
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

    final recorded = <({String path, String body, String uri})>[];
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      recorded.add((
        path: options.path,
        body: bodyText,
        uri: options.uri.toString(),
      ));
      if (options.path.contains('complain_sub_category')) {
        return _jsonResponse(_sampleSubCategoryPayload());
      }
      if (options.path.contains('complain_category')) {
        return _jsonResponse(_sampleCategoryPayload());
      }
      return _jsonResponse(_sampleBarcodePayload());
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
        home: ComplainScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Type*'), findsOneWidget);
    expect(find.text('Category*'), findsOneWidget);
    expect(find.text('Sub Category*'), findsOneWidget);
    expect(find.text('Barcode*'), findsOneWidget);
    expect(find.text('Description*'), findsOneWidget);
    expect(find.text('Bulk Complain'), findsOneWidget);
    expect(find.text('Upload CSV File'), findsOneWidget);

    // Guard: Sub Category requires Category first
    await tester.tap(find.widgetWithText(TextFormField, 'Select Sub Category'));
    await tester.pumpAndSettle();
    expect(find.text('Please select Category first'), findsOneWidget);

    // Select Type = issue
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    expect(find.text('issue'), findsOneWidget);
    expect(find.text('notify/modify'), findsOneWidget);
    await tester.tap(find.text('issue').last);
    await tester.pumpAndSettle();

    // Open Category dialog (Image 2 style: title 'Category', hint 'Search', all rows shown)
    await tester.tap(find.widgetWithText(TextFormField, 'Select Category'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Category')), findsOneWidget);
    expect(find.text('DELIVERY ISSUE'), findsOneWidget);
    expect(find.text('PROOF OF DELIVERY'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search'),
      'g',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    await tester.tap(find.text('DELIVERY ISSUE'));
    await tester.pumpAndSettle();
    expect(find.text('DELIVERY ISSUE'), findsOneWidget);

    // Open Sub Category dialog -> search 'a' -> select 'OUT FOR DELIVERY FAILED'
    await tester.tap(find.widgetWithText(TextFormField, 'Select Sub Category'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Sub Category')), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search'),
      'a',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('MULTIPLE PIECE SHIPMENT RELATED'), findsOneWidget);
    expect(find.text('OUT FOR DELIVERY FAILED'), findsOneWidget);
    await tester.tap(find.text('OUT FOR DELIVERY FAILED'));
    await tester.pumpAndSettle();
    expect(find.text('OUT FOR DELIVERY FAILED'), findsOneWidget);

    // Open Barcode dialog -> search 'D22324069' -> select
    await tester.tap(find.widgetWithText(TextFormField, 'Select Barcode'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Barcode')), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search'),
      'D22324069',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    final barcodeRowFinder = find.descendant(
      of: find.byType(ListView),
      matching: find.text('D22324069'),
    );
    expect(barcodeRowFinder, findsOneWidget);
    await tester.tap(barcodeRowFinder);
    await tester.pumpAndSettle();
    expect(find.text('D22324069'), findsOneWidget);
    expect(find.text('RAJKOT • GUJARAT • not_used'), findsOneWidget);

    // Switching Category to 'PROOF OF DELIVERY' clears previous Sub Category
    await tester.tap(find.widgetWithText(TextFormField, 'DELIVERY ISSUE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PROOF OF DELIVERY'));
    await tester.pumpAndSettle();
    expect(find.text('PROOF OF DELIVERY'), findsOneWidget);
    expect(find.text('OUT FOR DELIVERY FAILED'), findsNothing);

    expect(
      recorded.any(
        (r) =>
            r.path.contains('complain_category') &&
            r.body == 'customer_id=16&search=g',
      ),
      isTrue,
    );
    expect(
      recorded.any(
        (r) =>
            r.path.contains('complain_sub_category') &&
            r.body == 'customer_id=16&category_name=DELIVERY+ISSUE&search=a',
      ),
      isTrue,
    );
    expect(
      recorded.any(
        (r) => r.uri.contains('barcode?search=D22324069'),
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  test(
      'ComplainRepository.addComplain posts multipart/form-data matching curl',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();

    RequestOptions? captured;
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, _) async {
      captured = options;
      return _jsonResponse({
        'result': true,
        'message': 'Complaint submitted successfully',
      });
    });

    final samplePng = img.encodePng(img.Image(width: 2, height: 2));
    final repo = ComplainRepository(apiClient: ApiClient(dio: dio));
    final res = await repo.addComplain(
      typeId: '2',
      categoryId: '6',
      subCategoryId: '6',
      barcode: 'D22324069',
      description: 'test complain',
      imageName: 'complaint_image.jpg',
      imageBytes: Uint8List.fromList(samplePng),
    );

    expect(res.result, isTrue);
    expect(res.message, 'Complaint submitted successfully');
    expect(captured, isNotNull);
    expect(captured!.path, AppUrl.addComplain);
    expect(captured!.headers['Accept'], 'application/json');
    expect(captured!.headers['Authorization'], 'Bearer test-token');
    expect(captured!.data, isA<FormData>());

    final formData = captured!.data as FormData;
    final fieldsMap = {for (final f in formData.fields) f.key: f.value};
    expect(fieldsMap, {
      'type_id': '2',
      'category_id': '6',
      'sub_category_id': '6',
      'barcode': 'D22324069',
      'description': 'test complain',
    });
    expect(formData.files, hasLength(1));
    expect(formData.files.first.key, 'image');
    expect(formData.files.first.value.filename, 'complaint_image.jpg');
  });

  testWidgets(
      'ComplainScreen submits form with image and redirects to ComplainHistory',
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

    RequestOptions? addComplainRequest;
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, _) async {
      if (options.path.contains('complain_sub_category')) {
        return _jsonResponse({
          'result': true,
          'message': 'Data Get Successfully',
          'data': [
            {
              'id': 6,
              'category_name': 'PROOF OF DELIVERY',
              'sub_category_name': 'SHIPMENT UNDELIVERED',
              'description': null,
            },
          ],
        });
      }
      if (options.path.contains('complain_category')) {
        return _jsonResponse(_sampleCategoryPayload());
      }
      if (options.path.contains('add_complain')) {
        addComplainRequest = options;
        return _jsonResponse({
          'result': true,
          'message': 'Complain added successfully',
        });
      }
      if (options.path.contains('complains')) {
        return _jsonResponse({
          'result': true,
          'message': 'Data Get Successfully',
          'data': [
            {
              'id': 15,
              'complain_no': '420014',
              'barcode': 'D22324069',
              'name': '',
              'description': 'test complain',
              'image': 'assets/images/compain/17975889389980.jpg',
              'status': 'pending',
              'type_name': 'NOTIFY/MODIFY',
              'category_name': 'PROOF OF DELIVERY',
              'sub_category_name': 'SHIPMENT UNDELIVERED',
              'date': '2026-12-18 15:45:38',
            },
          ],
        });
      }
      return _jsonResponse(_sampleBarcodePayload());
    });

    final apiClient = ApiClient(dio: dio);
    final controller = ComplainController(
      barcodeRepository: BarcodeRepository(apiClient: apiClient),
      complainRepository: ComplainRepository(apiClient: apiClient),
      customerIdProvider: () => '16',
    );
    final samplePng = Uint8List.fromList(
      img.encodePng(img.Image(width: 2, height: 2)),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        routes: {
          AppScreen.complainHistory: (_) =>
              ComplainHistory(controller: controller),
        },
        home: ComplainScreen(
          controller: controller,
          imagePickerOverride: (_) async => XFile.fromData(
            samplePng,
            path: 'complaint_image.png',
            name: 'complaint_image.png',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Pick Type = notify/modify -> type_id = 2
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('notify/modify').last);
    await tester.pumpAndSettle();

    // Pick Category id 6
    await tester.tap(find.widgetWithText(TextFormField, 'Select Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PROOF OF DELIVERY'));
    await tester.pumpAndSettle();

    // Pick Sub Category id 6
    await tester.tap(find.widgetWithText(TextFormField, 'Select Sub Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SHIPMENT UNDELIVERED'));
    await tester.pumpAndSettle();

    // Pick Barcode D22324069
    await tester.tap(find.widgetWithText(TextFormField, 'Select Barcode'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Search'),
      'D22324069',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('D22324069').last);
    await tester.pumpAndSettle();

    // Enter description
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description'),
      'test complain',
    );

    // Pick complaint image
    final imageIconFinder = find.byIcon(Icons.image_outlined);
    await tester.ensureVisible(imageIconFinder);
    await tester.tap(imageIconFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('complaint_image.png'), findsOneWidget);

    // Tap top card SUBMIT button
    final submitBtn = find.widgetWithText(ElevatedButton, 'SUBMIT').first;
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(addComplainRequest, isNotNull);
    expect(addComplainRequest!.data, isA<FormData>());
    final formData = addComplainRequest!.data as FormData;
    final fieldsMap = {for (final f in formData.fields) f.key: f.value};
    expect(fieldsMap, {
      'type_id': '2',
      'category_id': '6',
      'sub_category_id': '6',
      'barcode': 'D22324069',
      'description': 'test complain',
    });
    expect(formData.files, hasLength(1));
    expect(formData.files.first.key, 'image');
    expect(formData.files.first.value.filename, 'complaint_image.png');

    // Redirected to ComplainHistory and loaded complaints list
    expect(find.byType(ComplainHistory), findsOneWidget);
    expect(find.textContaining('420014'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
      'ComplainRepository.getComplains sends form-urlencoded customer_id and parses items',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await PreferenceManager.setUserId(16);

    RequestOptions? captured;
    String? capturedBody;

    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      captured = options;
      capturedBody = bodyText;
      return _jsonResponse({
        'result': true,
        'message': 'Data Get Successfully',
        'data': [
          {
            'id': 15,
            'complain_no': '420014',
            'barcode': 'D22324069',
            'name': '',
            'description': 'test test complain',
            'image': 'assets/images/compain/17975889389980.jpg',
            'status': 'pending',
            'type_name': 'h',
            'category_name': 'DELIVERY ISSUE',
            'sub_category_name': 'RE SCHEDULE DELIVERY',
            'date': '2026-12-18 15:45:38',
          },
          {
            'id': 14,
            'complain_no': '160213',
            'barcode': 'D22324069',
            'name': '',
            'description': 'test complain',
            'image': 'assets/images/compain/17975874071353.jpg',
            'status': 'pending',
            'type_name': 'ISSUE WITH COMPLAIN',
            'category_name': 'PROOF OF DELIVERY',
            'sub_category_name': 'SHIPMENT UNDELIVERED',
            'date': '2026-12-18 15:20:07',
          },
        ],
      });
    });

    final repo = ComplainRepository(apiClient: ApiClient(dio: dio));
    final res = await repo.getComplains(customerId: '16');

    expect(res.result, isTrue);
    expect(res.data, hasLength(2));
    expect(res.data.first.id, 15);
    expect(res.data.first.complainNo, '420014');
    expect(res.data.first.barcode, 'D22324069');
    expect(res.data.first.status, 'pending');
    expect(res.data.first.categoryName, 'DELIVERY ISSUE');
    expect(res.data.first.subCategoryName, 'RE SCHEDULE DELIVERY');
    expect(
      res.data.first.resolvedImageUrl,
      'https://luckyenterprise.co/public/assets/images/compain/17975889389980.jpg',
    );
    expect(captured, isNotNull);
    expect(captured!.path, AppUrl.complains);
    expect(captured!.method, 'POST');
    expect(captured!.contentType, Headers.formUrlEncodedContentType);
    expect(captured!.headers['Accept'], 'application/json');
    expect(captured!.headers['Authorization'], 'Bearer test-token');
    expect(capturedBody, 'customer_id=16');
  });

  testWidgets(
      'ComplainHistory renders screenshot card layout, opens details on eye tap, and notifies on chat tap',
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

    final chatMessages = <Map<String, dynamic>>[];
    final recordedRequests = <({String path, String body})>[];

    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      recordedRequests.add((path: options.path, body: bodyText));
      if (options.path.contains('message_chat_list')) {
        return _jsonResponse({
          'result': true,
          'message': 'Data Get Successfully',
          'data': List<Map<String, dynamic>>.from(chatMessages),
        });
      }
      if (options.path.contains('add_message')) {
        chatMessages.addAll([
          {'sender': 16, 'message': 'hi'},
          {'sender': null, 'message': 'hello'},
        ]);
        return _jsonResponse({
          'result': true,
          'message': 'Message sent successfully',
        });
      }
      return _jsonResponse({
        'result': true,
        'message': 'Data Get Successfully',
        'data': [
          {
            'id': 15,
            'complain_no': '420014',
            'barcode': 'D22324069',
            'name': '',
            'description': 'test test complain',
            'image': 'assets/images/compain/17975889389980.jpg',
            'status': 'pending',
            'type_name': 'h',
            'category_name': 'DELIVERY ISSUE',
            'sub_category_name': 'RE SCHEDULE DELIVERY',
            'date': '2026-12-18 15:45:38',
          },
          {
            'id': 14,
            'complain_no': '160213',
            'barcode': 'D22324069',
            'name': '',
            'description': 'test complain',
            'image': 'assets/images/compain/17975874071353.jpg',
            'status': 'pending',
            'type_name': 'ISSUE WITH COMPLAIN',
            'category_name': 'PROOF OF DELIVERY',
            'sub_category_name': 'SHIPMENT UNDELIVERED',
            'date': '2026-12-18 15:20:07',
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

    expect(find.text('Complaint History'), findsOneWidget);
    expect(find.textContaining('Complain No. :'), findsNWidgets(2));
    expect(find.textContaining('420014'), findsOneWidget);
    expect(find.textContaining('160213'), findsOneWidget);
    expect(find.textContaining('Barcode :'), findsNWidgets(2));
    expect(find.textContaining('D22324069'), findsNWidgets(2));
    expect(find.textContaining('Status :'), findsNWidgets(2));
    expect(find.textContaining('pending'), findsNWidgets(2));
    expect(find.text('0'), findsNWidgets(2));
    expect(find.byType(FloatingActionButton), findsOneWidget);

    // Tap Eye button on first card to open Complaint Details dialog
    await tester.tap(find.byTooltip('View Details').first);
    await tester.pumpAndSettle();
    expect(find.text('Complaint Details'), findsOneWidget);
    expect(find.text('DELIVERY ISSUE'), findsOneWidget);
    expect(find.text('RE SCHEDULE DELIVERY'), findsOneWidget);
    expect(find.text('test test complain'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Close'));
    await tester.pumpAndSettle();
    expect(find.text('Complaint Details'), findsNothing);

    // Tap Chat button on first card -> opens ComplainChatScreen ("Send Message")
    await tester.tap(find.byTooltip('Chat').first);
    await tester.pumpAndSettle();
    expect(find.byType(ComplainChatScreen), findsOneWidget);
    expect(find.text('Send Message'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Message'), 'hi');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('hi'), findsOneWidget);
    expect(find.text('hello'), findsOneWidget);
    final hiAlign = tester.widget<Align>(
      find.ancestor(of: find.text('hi'), matching: find.byType(Align)).first,
    );
    final helloAlign = tester.widget<Align>(
      find.ancestor(of: find.text('hello'), matching: find.byType(Align)).first,
    );
    expect(hiAlign.alignment, Alignment.centerRight);
    expect(helloAlign.alignment, Alignment.centerLeft);
    expect(
      recordedRequests.any(
        (r) => r.path.contains('add_message') && r.body == 'message=hi&complain_id=15',
      ),
      isTrue,
    );
    expect(
      recordedRequests
          .where((r) => r.path.contains('message_chat_list') && r.body == 'complain_id=15')
          .length,
      greaterThanOrEqualTo(2),
    );
    expect(tester.takeException(), isNull);
  });

  test(
      'ComplainRepository chat APIs send form-urlencoded requests without sender_id and parse sender field',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
    await PreferenceManager.setUserId(16);

    final requests = <({RequestOptions options, String body})>[];
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, bodyText) async {
      requests.add((options: options, body: bodyText));
      if (options.path.contains('add_message')) {
        return _jsonResponse({
          'result': true,
          'message': 'Message Added Successfully',
        });
      }
      return _jsonResponse({
        'result': true,
        'message': 'Data Get Successfully',
        'data': [
          {
            'sender': 16,
            'message': 'hi',
          },
          {
            'sender': null,
            'message': 'hello',
          },
        ],
      });
    });

    final repo = ComplainRepository(apiClient: ApiClient(dio: dio));
    final addRes = await repo.addMessage(
      message: 'hi',
      complainId: '15',
    );
    final listRes = await repo.getMessageChatList(complainId: '15');

    expect(addRes.result, isTrue);
    expect(listRes.result, isTrue);
    expect(listRes.data, hasLength(2));
    expect(listRes.data[0].isSentByCustomer('16'), isTrue);
    expect(listRes.data[0].message, 'hi');
    expect(listRes.data[1].isSentByCustomer('16'), isFalse);
    expect(listRes.data[1].message, 'hello');

    expect(requests[0].options.path, AppUrl.addMessage);
    expect(requests[0].options.contentType, Headers.formUrlEncodedContentType);
    expect(requests[0].options.headers['Accept'], 'application/json');
    expect(requests[0].options.headers['Authorization'], 'Bearer test-token');
    expect(requests[0].body, 'message=hi&complain_id=15');

    expect(requests[1].options.path, AppUrl.messageChatList);
    expect(requests[1].options.contentType, Headers.formUrlEncodedContentType);
    expect(requests[1].options.headers['Accept'], 'application/json');
    expect(requests[1].options.headers['Authorization'], 'Bearer test-token');
    expect(requests[1].body, 'complain_id=15');
  });

  test(
      'ComplainRepository.bulkComplain uploads multipart complain_csv matching curl',
      () async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();

    RequestOptions? captured;
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, _) async {
      captured = options;
      return _jsonResponse({
        'result': true,
        'message': 'Bulk complain uploaded successfully',
      });
    });

    final repo = ComplainRepository(apiClient: ApiClient(dio: dio));
    final csvBytes = Uint8List.fromList(utf8.encode('barcode,type\nD22324069,1\n'));
    final res = await repo.bulkComplain(
      csvBytes: csvBytes,
      fileName: 'complains.csv',
    );

    expect(res.result, isTrue);
    expect(res.message, 'Bulk complain uploaded successfully');
    expect(captured, isNotNull);
    expect(captured!.path, AppUrl.bulkComplain);
    expect(captured!.headers['Accept'], 'application/json');
    expect(captured!.headers['Authorization'], 'Bearer test-token');
    expect(captured!.data, isA<FormData>());
    final formData = captured!.data as FormData;
    expect(formData.files, hasLength(1));
    expect(formData.files.first.key, 'complain_csv');
    expect(formData.files.first.value.filename, 'complains.csv');
  });

  testWidgets(
      'ComplainScreen Bulk Complain picks CSV, uploads complain_csv, and redirects to ComplainHistory',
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

    RequestOptions? bulkRequest;
    final dio = Dio(
      BaseOptions(
        baseUrl: AppUrl.baseURL,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    dio.httpClientAdapter = _MockDioAdapter((options, _) async {
      if (options.path.contains('bulk_complain')) {
        bulkRequest = options;
        return _jsonResponse({
          'result': true,
          'message': 'Bulk complain uploaded successfully',
        });
      }
      if (options.path.contains('complains')) {
        return _jsonResponse({
          'result': true,
          'message': 'Data Get Successfully',
          'data': [
            {
              'id': 20,
              'complain_no': '500123',
              'barcode': 'D22324069',
              'status': 'pending',
            },
          ],
        });
      }
      return _jsonResponse({'result': true, 'data': []});
    });

    final apiClient = ApiClient(dio: dio);
    final controller = ComplainController(
      barcodeRepository: BarcodeRepository(apiClient: apiClient),
      complainRepository: ComplainRepository(apiClient: apiClient),
      customerIdProvider: () => '16',
    );
    final csvBytes =
        Uint8List.fromList(utf8.encode('barcode,description\nD22324069,test\n'));

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        routes: {
          AppScreen.complainHistory: (_) =>
              ComplainHistory(controller: controller),
        },
        home: ComplainScreen(
          controller: controller,
          csvPickerOverride: () async => (
            name: 'complains.csv',
            bytes: csvBytes,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Submitting without CSV shows validation snackbar
    final bulkSubmitBtn = find.widgetWithText(ElevatedButton, 'SUBMIT').last;
    await tester.ensureVisible(bulkSubmitBtn);
    await tester.tap(bulkSubmitBtn);
    await tester.pumpAndSettle();
    expect(find.text('Please select a CSV file'), findsOneWidget);

    // Pick CSV file
    final csvBtn = find.byTooltip('Upload CSV File');
    await tester.ensureVisible(csvBtn);
    await tester.tap(csvBtn);
    await tester.pumpAndSettle();
    expect(find.text('complains.csv'), findsOneWidget);

    // Submit bulk complain CSV
    await tester.ensureVisible(bulkSubmitBtn);
    await tester.tap(bulkSubmitBtn);
    await tester.pumpAndSettle();

    expect(bulkRequest, isNotNull);
    expect(bulkRequest!.data, isA<FormData>());
    final formData = bulkRequest!.data as FormData;
    expect(formData.files, hasLength(1));
    expect(formData.files.first.key, 'complain_csv');
    expect(formData.files.first.value.filename, 'complains.csv');

    expect(find.byType(ComplainHistory), findsOneWidget);
    expect(find.textContaining('500123'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
