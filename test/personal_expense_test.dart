import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/network/api_exception.dart';
import 'package:omjaycargo/staff/models/employee.dart';
import 'package:omjaycargo/staff/models/personal_expense_models.dart';
import 'package:omjaycargo/staff/screens/home_screen.dart';
import 'package:omjaycargo/staff/screens/personal_expense_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/hrms_expense_service.dart';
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

HrmsExpenseService _createTestExpenseService(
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
  return HrmsExpenseService(apiClient: ApiClient(dio: dio));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PersonalExpense model', () {
    test('parses fields, amounts, calendar dates, and relative bill_image', () {
      final expense = PersonalExpense.fromJson({
        'id': '42',
        'employee_id': 107,
        'personal_expenses': '450.50',
        'expense_for': 'Highway Toll',
        'expense_date': '2026-12-18T00:00:00.000000Z',
        'notes': 'NH-48 toll receipt',
        'bill_image': 'personal_expenses/receipt_42.jpg',
        'status': 'pending',
        'admin_remark': 'Under review',
        'created_at': '2026-12-18T05:30:00Z',
      });

      expect(expense.id, 42);
      expect(expense.employeeId, '107');
      expect(expense.amount, 450.5);
      expect(expense.formattedAmount, '₹450.50');
      expect(expense.expenseFor, 'Highway Toll');
      expect(expense.expenseDate, '2026-12-18');
      expect(expense.notes, 'NH-48 toll receipt');
      expect(
        expense.resolvedBillImageUrl,
        'https://hrms.luckyenterprise.co/storage/personal_expenses/receipt_42.jpg',
      );
      expect(expense.status, 'pending');
      expect(expense.remarks, 'Under review');
      expect(expense.createdAt, isNotNull);
    });

    test('keeps absolute bill_image_url untouched and formats whole rupees', () {
      final expense = PersonalExpense.fromJson({
        'id': 5,
        'employee_id': 107,
        'personal_expenses': 500,
        'expense_for': 'Fuel',
        'expense_date': '2026-12-17',
        'bill_image_url': 'https://hrms.luckyenterprise.co/uploads/fuel.webp',
        'status': 'approved',
      });

      expect(expense.formattedAmount, '₹500');
      expect(
        expense.resolvedBillImageUrl,
        'https://hrms.luckyenterprise.co/uploads/fuel.webp',
      );
    });
  });

  group('HrmsExpenseService validation & API requests', () {
    test('validateBillImageMeta enforces jpeg/png/jpg/webp and 5MB max', () {
      expect(
        HrmsExpenseService.validateBillImageMeta(
          fileName: 'bill.jpeg',
          byteLength: 1024,
        ),
        isNull,
      );
      expect(
        HrmsExpenseService.validateBillImageMeta(
          fileName: 'bill.PNG',
          byteLength: 5 * 1024 * 1024,
        ),
        isNull,
      );
      expect(
        HrmsExpenseService.validateBillImageMeta(
          fileName: 'bill.webp',
          byteLength: 2048,
        ),
        isNull,
      );
      expect(
        HrmsExpenseService.validateBillImageMeta(
          fileName: 'bill.pdf',
          byteLength: 1024,
        ),
        contains('JPEG, JPG, PNG, or WEBP'),
      );
      expect(
        HrmsExpenseService.validateBillImageMeta(
          fileName: 'big.jpg',
          byteLength: 5 * 1024 * 1024 + 1,
        ),
        contains('5 MB'),
      );
    });

    test('submitPersonalExpense sends JSON when no bill_image is provided', () async {
      RequestOptions? captured;
      final service = _createTestExpenseService((options) async {
        captured = options;
        return _jsonResponse({
          'status': true,
          'message': 'Expense submitted successfully.',
        });
      });

      final msg = await service.submitPersonalExpense(
        employeeId: '107',
        email: 'test211@gmail.com',
        personalExpenses: 320,
        expenseFor: 'Fuel',
        expenseDate: '2026-12-18',
        notes: 'Bike petrol',
      );

      expect(msg, 'Expense submitted successfully.');
      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(captured!.uri.toString(), AppUrl.personalExpenses);
      expect(captured!.data, isA<Map<String, dynamic>>());
      final body = captured!.data as Map<String, dynamic>;
      expect(body['employee_id'], 107);
      expect(body['email'], 'test211@gmail.com');
      expect(body['personal_expenses'], 320);
      expect(body['expense_for'], 'Fuel');
      expect(body['expense_date'], '2026-12-18');
      expect(body['notes'], 'Bike petrol');
      expect(body.containsKey('bill_image'), isFalse);
    });

    test('submitPersonalExpense sends multipart/form-data when uploading bill_image', () async {
      RequestOptions? captured;
      final service = _createTestExpenseService((options) async {
        captured = options;
        return _jsonResponse({
          'status': true,
          'message': 'Saved with receipt.',
        });
      });

      final msg = await service.submitPersonalExpense(
        employeeId: '107',
        email: 'test211@gmail.com',
        personalExpenses: 750.5,
        expenseFor: 'Courier Packaging',
        expenseDate: '2026-12-18',
        billImageName: 'receipt.png',
        billImageBytes: Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
      );

      expect(msg, 'Saved with receipt.');
      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(captured!.uri.toString(), AppUrl.personalExpenses);
      expect(captured!.data, isA<FormData>());
      expect(
        captured!.headers[Headers.contentTypeHeader]?.toString(),
        contains('multipart/form-data'),
      );

      final formData = captured!.data as FormData;
      final fields = Map<String, String>.fromEntries(formData.fields);
      expect(fields['employee_id'], '107');
      expect(fields['email'], 'test211@gmail.com');
      expect(fields['personal_expenses'], '750.5');
      expect(fields['expense_for'], 'Courier Packaging');
      expect(fields['expense_date'], '2026-12-18');
      expect(formData.files.length, 1);
      expect(formData.files.first.key, 'bill_image');
      expect(formData.files.first.value.filename, 'receipt.png');
    });

    test('submitPersonalExpense sends multipart/form-data from file path', () async {
      final tempDir = await Directory.systemTemp.createTemp('expense_file_');
      addTearDown(() => tempDir.delete(recursive: true));
      final tempBill = File('${tempDir.path}/bill_file.jpg');
      await tempBill.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

      RequestOptions? captured;
      final service = _createTestExpenseService((options) async {
        captured = options;
        return _jsonResponse({'status': true, 'message': 'Uploaded file.'});
      });

      final msg = await service.submitPersonalExpense(
        employeeId: '107',
        email: 'test211@gmail.com',
        personalExpenses: 210,
        expenseFor: 'Parking',
        expenseDate: '2026-12-18',
        billImagePath: tempBill.path,
      );

      expect(msg, 'Uploaded file.');
      expect(captured!.data, isA<FormData>());
      final formData = captured!.data as FormData;
      expect(formData.files.first.key, 'bill_image');
      expect(formData.files.first.value.filename, 'bill_file.jpg');
    });

    test('compressBillImageIfNeeded compresses >800KB image under 800KB',
        () async {
      // Uncompressed 650x650 PNG (~1.27 MB) exceeds 800 KB target.
      final image = img.Image(width: 650, height: 650);
      for (int y = 0; y < 650; y++) {
        for (int x = 0; x < 650; x++) {
          image.setPixelRgb(x, y, x % 256, y % 256, (x + y) % 256);
        }
      }
      final largePng = img.encodePng(image, level: 0);
      expect(largePng.length, greaterThan(HrmsExpenseService.targetUploadBytes));

      RequestOptions? captured;
      final service = _createTestExpenseService((options) async {
        captured = options;
        return _jsonResponse({'status': true, 'message': 'Compressed OK'});
      });

      final msg = await service.submitPersonalExpense(
        employeeId: '107',
        email: 'test211@gmail.com',
        personalExpenses: 250,
        expenseFor: 'Fuel test',
        expenseDate: '2026-12-18',
        billImageName: 'large_bill.png',
        billImageBytes: largePng,
      );

      expect(msg, 'Compressed OK');
      final formData = captured!.data as FormData;
      final uploadedFile = formData.files.first.value;
      expect(uploadedFile.filename, 'large_bill.jpg');
      expect(
        uploadedFile.length,
        lessThanOrEqualTo(HrmsExpenseService.targetUploadBytes),
      );
    });

    test('ApiException maps HTTP 413 HTML response cleanly', () {
      final req = RequestOptions(path: AppUrl.personalExpenses);
      final err = DioException.badResponse(
        statusCode: 413,
        requestOptions: req,
        response: Response(
          requestOptions: req,
          statusCode: 413,
          data: '<html><title>413 Request Entity Too Large</title></html>',
        ),
      );
      final apiErr = ApiException.fromDioError(err);
      expect(apiErr.message, contains('413'));
      expect(apiErr.message, contains('too large'));
    });

    test('getPersonalExpenses sends email and optional status query param', () async {
      final uris = <Uri>[];
      final service = _createTestExpenseService((options) async {
        uris.add(options.uri);
        return _jsonResponse({
          'status': true,
          'data': [
            {
              'id': 1,
              'employee_id': 107,
              'personal_expenses': 100,
              'expense_for': 'Tea',
              'expense_date': '2026-12-17',
              'status': 'pending',
            },
            {
              'id': 2,
              'employee_id': 107,
              'personal_expenses': 500,
              'expense_for': 'Fuel',
              'expense_date': '2026-12-18',
              'status': 'pending',
            },
          ],
        });
      });

      final all = await service.getPersonalExpenses(
        '107',
        email: 'test211@gmail.com',
      );
      expect(all.length, 2);
      expect(all.first.id, 2); // sorted newest first
      expect(
        uris.first.toString(),
        'https://hrms.luckyenterprise.co/api/personal-expenses/107?email=test211%40gmail.com',
      );

      await service.getPersonalExpenses(
        '107',
        email: 'test211@gmail.com',
        status: 'pending',
      );
      expect(
        uris.last.toString(),
        'https://hrms.luckyenterprise.co/api/personal-expenses/107?email=test211%40gmail.com&status=pending',
      );
    });
  });

  group('PersonalExpenseScreen & HomeScreen widget tests', () {
    testWidgets('submits expense with bill_image and switches to history tab',
        (tester) async {
      // Valid 1x1 transparent PNG bytes so Image.memory decodes cleanly in tests.
      final validPngBytes = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ]);

      final capturedCalls = <RequestOptions>[];
      final submittedItems = <Map<String, dynamic>>[];

      final service = _createTestExpenseService((options) async {
        capturedCalls.add(options);
        if (options.method == 'POST') {
          submittedItems.add({
            'id': 11,
            'employee_id': 107,
            'personal_expenses': 640,
            'expense_for': 'Diesel',
            'expense_date': '2026-12-18',
            'notes': 'Delivery van',
            'bill_image': 'personal_expenses/bill_test.png',
            'status': 'pending',
          });
          return _jsonResponse({
            'status': true,
            'message': 'Expense recorded!',
          });
        }
        return _jsonResponse({
          'status': true,
          'data': submittedItems,
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: PersonalExpenseScreen(
            employeeId: '107',
            email: 'test211@gmail.com',
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Test Staff',
                email: 'test211@gmail.com',
              ),
            ),
            expenseService: service,
            imagePickerOverride: (_) async => XFile.fromData(
              validPngBytes,
              path: 'bill_test.png',
              name: 'bill_test.png',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. Fuel, Toll, Travel, Lunch'),
        'Diesel',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. 450'),
        '640',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Optional details or remarks'),
        'Delivery van',
      );

      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      expect(find.text('bill_test.png'), findsOneWidget);

      final submitBtn = find.widgetWithText(FilledButton, 'Submit Expense');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Expense recorded!'), findsOneWidget);
      expect(find.text('Personal Expenses'), findsOneWidget);
      expect(find.text('Claim & Reimbursement'), findsOneWidget);
      expect(find.text('Add Expense'), findsOneWidget);
      expect(find.text('Expense History'), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('1 Claim'), findsOneWidget);
      expect(find.text('Diesel'), findsOneWidget);
      expect(find.text('₹640'), findsWidgets);
      expect(find.text('View Bill Image'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);

      final postCall = capturedCalls.firstWhere((c) => c.method == 'POST');
      expect(postCall.data, isA<FormData>());

      await tester.tap(find.widgetWithText(ChoiceChip, 'Pending'));
      await tester.pumpAndSettle();

      final pendingGet = capturedCalls.last;
      expect(pendingGet.method, 'GET');
      expect(pendingGet.queryParameters['status'], 'pending');
    });

    testWidgets(
        'PersonalExpenseScreen renders Stitch history panel cleanly at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final expenses = [
        PersonalExpense(
          id: 1,
          employeeId: '107',
          amount: 2150,
          expenseFor: 'Fuel & Highway Toll',
          expenseDate: '2026-12-24',
          notes: 'Mumbai-Pune Route',
          billImage: 'personal_expenses/toll.png',
          status: 'pending',
        ),
        PersonalExpense(
          id: 2,
          employeeId: '107',
          amount: 1270,
          expenseFor: 'Client Dispatch Lunch',
          expenseDate: '2026-12-21',
          notes: 'Andheri Hub',
          remarks: 'Settled in Dec Payroll',
          status: 'approved',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: PersonalExpenseScreen(
            employeeId: '107',
            email: 'test211@gmail.com',
            initialExpenses: expenses,
            initialTabIndex: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Personal Expenses'), findsOneWidget);
      expect(find.text('Claim & Reimbursement'), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('₹2150'), findsWidgets);
      expect(find.text('2 Claims'), findsOneWidget);
      expect(find.text('Fuel & Highway Toll'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget);
      expect(find.text('Client Dispatch Lunch'), findsOneWidget);
      expect(find.text('APPROVED'), findsOneWidget);
      expect(find.text('View Bill Image'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Add Expense'));
      await tester.pumpAndSettle();
      expect(find.text('Expense For *'), findsWidgets);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'PersonalExpenseScreen keeps header and filter bar fixed while only list scrolls',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final expenses = List.generate(
        5,
        (i) => PersonalExpense(
          id: i + 1,
          employeeId: '107',
          amount: 500 + (i * 100),
          expenseFor: 'Expense Item ${i + 1}',
          expenseDate: '2026-12-${(24 - i).toString().padLeft(2, '0')}',
          notes: 'Route ${i + 1}',
          status: 'pending',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PersonalExpenseScreen(
            employeeId: '107',
            email: 'test211@gmail.com',
            initialExpenses: expenses,
            initialTabIndex: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getCenter(find.text('Personal Expenses')).dx,
        closeTo(180.0, 1.0),
      );
      expect(find.byTooltip('Menu'), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsOneWidget);
      final menuBeforeY = tester.getTopLeft(find.byTooltip('Menu')).dy;
      final headerBeforeY =
          tester.getTopLeft(find.text('Personal Expenses')).dy;
      final kpiBeforeY = tester.getTopLeft(find.text('Pending Approval')).dy;
      final secondItemBeforeY =
          tester.getTopLeft(find.text('Expense Item 2')).dy;

      await tester.drag(find.byType(ListView), const Offset(0, -80));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.byTooltip('Menu')).dy, menuBeforeY);
      expect(
        tester.getTopLeft(find.text('Personal Expenses')).dy,
        headerBeforeY,
      );
      expect(
        tester.getTopLeft(find.text('Pending Approval')).dy,
        lessThan(kpiBeforeY),
      );
      expect(
        tester.getTopLeft(find.text('Expense Item 2')).dy,
        lessThan(secondItemBeforeY),
      );

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'PersonalExpenseScreen centers loading indicator inside history list viewport',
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

      await tester.pumpWidget(
        MaterialApp(
          home: PersonalExpenseScreen(
            employeeId: '107',
            email: 'test211@gmail.com',
            initialTabIndex: 1,
            expenseService: HrmsExpenseService(apiClient: ApiClient(dio: dio)),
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
      expect(loaderCenterRect.height, greaterThan(220.0));

      completer.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen displays Personal Expenses tile', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Test Staff',
                email: 'test211@gmail.com',
              ),
            ),
            initialEmployee: Employee(
              uid: '107',
              id: '107',
              name: 'Test Staff',
              email: 'test211@gmail.com',
              embeddings: const {},
              registeredAt: DateTime(2026, 12, 18),
            ),
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Personal Expenses'), findsOneWidget);
    });
  });
}
