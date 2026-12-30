import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/staff/models/employee.dart';
import 'package:omjaycargo/staff/models/payslip_models.dart';
import 'package:omjaycargo/staff/screens/home_screen.dart';
import 'package:omjaycargo/staff/screens/payslip_detail_screen.dart';
import 'package:omjaycargo/staff/screens/payslip_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/hrms_payslip_service.dart';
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

Map<String, dynamic> _samplePayslipJson({bool includePayrollRun = false}) => {
      'id': 404,
      'payroll_entry_id': 730,
      'employee_id': 47,
      'branch_id': 2,
      'office_address':
          '104-105 ORBIT PLAZA,DR.YAGNIK ROAD, NEAR SWAMI VIVEKANANAD STATUE,RAJKOT-360001',
      'office_phone': '8866000042',
      'payslip_number': 'PS-202611-0047',
      'pay_period_start': '2026-11-01T00:00:00.000000Z',
      'pay_period_end': '2026-11-30T00:00:00.000000Z',
      'pay_date': '2026-12-07T00:00:00.000000Z',
      'file_path': null,
      'pdf_url': 'https://hrms.luckyenterprise.co/api/payroll/payslips/404/pdf',
      'status': 'generated',
      'payment_mode': 'Online',
      'sent_at': null,
      'downloaded_at': null,
      'created_at': '2026-12-26T11:43:45.000000Z',
      'payroll_entry': {
        'id': 730,
        'payroll_run_id': 36,
        'employee_id': 47,
        'basic_salary': '54000.00',
        'component_earnings': '0.00',
        'personal_expenses': '0.00',
        'total_earnings': '54000.00',
        'total_deductions': '0.00',
        'gross_pay': '6480.00',
        'net_pay': '6480.00',
        'overtime_amount': '0.00',
        'per_day_salary': '2160.00',
        'unpaid_leave_deduction': '0.00',
        'working_days': 25,
        'present_days': '3.00',
        'full_present_days': 0,
        'half_days': '6.00',
        'holiday_days': 0,
        'paid_leave_days': '0.00',
        'unpaid_leave_days': '0.00',
        'absent_days': 0,
        'lop_days': '22.00',
        'lop_deduction': '47520.00',
        'effective_paid_days': '3.00',
        'overtime_hours': '0.00',
        'earnings_breakdown': {
          'PETROL': '0.00',
          'Basic Salary': 54000,
        },
        'deductions_breakdown': <dynamic>[],
        'notes': null,
        if (includePayrollRun)
          'payroll_run': {
            'id': 36,
            'title': 'NOVEMBER',
            'payroll_frequency': 'monthly',
            'pay_period_start': '2026-11-01',
            'pay_period_end': '2026-11-30',
            'pay_date': '2026-12-07',
            'status': 'completed',
          },
      },
      'employee': {
        'id': 47,
        'name': 'NIRAJ RATHOD',
        'email': 'NIRAJR@GMAIL.COM',
      },
    };

HrmsPayslipService _createTestPayslipService(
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
  return HrmsPayslipService(apiClient: ApiClient(dio: dio));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Payslip models & HrmsPayslipService', () {
    test('PayslipRecord parses payroll_entry, breakdowns, and employee cleanly',
        () {
      final slip = PayslipRecord.fromJson(
        _samplePayslipJson(includePayrollRun: true),
      );

      expect(slip.id, 404);
      expect(slip.payslipNumber, 'PS-202611-0047');
      expect(slip.status, 'generated');
      expect(slip.paymentMode, 'Online');
      expect(slip.displayMonthTitle, 'NOVEMBER 2026');
      expect(slip.formattedPayPeriod, '01 Nov 2026 - 30 Nov 2026');
      expect(slip.formattedPayDate, '07 Dec 2026');
      expect(slip.employee?.name, 'NIRAJ RATHOD');
      expect(slip.employee?.email, 'NIRAJR@GMAIL.COM');

      final entry = slip.payrollEntry!;
      expect(entry.basicSalary, 54000.0);
      expect(entry.netPay, 6480.0);
      expect(entry.lopDeduction, 47520.0);
      expect(entry.workingDays, 25.0);
      expect(entry.effectivePaidDays, 3.0);
      expect(entry.halfDays, 6.0);
      expect(entry.lopDays, 22.0);
      expect(entry.earningsBreakdown.length, 2);
      expect(entry.deductionsBreakdown, isEmpty);
      expect(entry.payrollRun?.title, 'NOVEMBER');
      expect(entry.payrollRun?.payrollFrequency, 'monthly');
    });

    test('PayslipRecord handles relative file_path and Map deductions_breakdown',
        () {
      final json = _samplePayslipJson();
      json['pdf_url'] = null;
      json['file_path'] = 'payslips/ps_404.pdf';
      (json['payroll_entry'] as Map)['deductions_breakdown'] = {'PF': 1200};
      final slip = PayslipRecord.fromJson(json);

      expect(
        slip.resolvedFileUrl,
        'https://hrms.luckyenterprise.co/storage/payslips/ps_404.pdf',
      );
      expect(slip.payrollEntry!.deductionsBreakdown.length, 1);
      expect(slip.payrollEntry!.deductionsBreakdown.first.label, 'PF');
      expect(slip.payrollEntry!.deductionsBreakdown.first.amount, 1200);
    });

    test('PayslipRecord resolves pdf_url and downloadPayslipPdf fetches bytes',
        () async {
      final slip = PayslipRecord.fromJson(_samplePayslipJson());
      expect(
        slip.downloadPdfUrl,
        'https://hrms.luckyenterprise.co/api/payroll/payslips/404/pdf',
      );

      final service = _createTestPayslipService((options) async {
        expect(
          options.uri.toString(),
          'https://hrms.luckyenterprise.co/api/payroll/payslips/404/pdf',
        );
        return ResponseBody.fromBytes(
          utf8.encode('%PDF-1.4 sample binary payload'),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/pdf'],
            'content-disposition': [
              'attachment; filename=payslip-PS-202611-0047.pdf',
            ],
          },
        );
      });

      final downloaded = await service.downloadPayslipPdf(slip);
      expect(downloaded.fileName, 'payslip-PS-202611-0047.pdf');
      expect(utf8.decode(downloaded.bytes), startsWith('%PDF-1.4'));
    });

    test('getPayslips and getPayslipDetail call the HRMS payroll endpoints',
        () async {
      final requestedUrls = <String>[];
      final service = _createTestPayslipService((options) async {
        requestedUrls.add(options.uri.toString());
        if (options.uri.toString().endsWith('/404/detail')) {
          return _jsonResponse({
            'status': true,
            'data': _samplePayslipJson(includePayrollRun: true),
          });
        }
        return _jsonResponse({
          'status': true,
          'data': [_samplePayslipJson()],
        });
      });

      final list = await service.getPayslips('47');
      expect(list.length, 1);
      expect(list.first.payslipNumber, 'PS-202611-0047');

      final detail = await service.getPayslipDetail(404);
      expect(detail.payrollEntry?.payrollRun?.title, 'NOVEMBER');
      expect(
        requestedUrls,
        [
          'https://hrms.luckyenterprise.co/api/payroll/payslips/47',
          'https://hrms.luckyenterprise.co/api/payroll/payslips/404/detail',
        ],
      );
    });
  });

  group('PayslipScreen, PayslipDetailScreen & HomeScreen UI', () {
    testWidgets(
        'PayslipScreen renders list, Download PDF button, and opens PayslipDetailScreen',
        (tester) async {
      final downloadedSlips = <String>[];
      final service = _createTestPayslipService((options) async {
        if (options.uri.toString().endsWith('/404/detail')) {
          return _jsonResponse({
            'status': true,
            'data': _samplePayslipJson(includePayrollRun: true),
          });
        }
        return _jsonResponse({
          'status': true,
          'data': [_samplePayslipJson()],
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: PayslipScreen(
            employeeId: '47',
            payslipService: service,
            downloadPdfOverride: (ctx, slip) async {
              downloadedSlips.add(slip.downloadPdfUrl);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Payslips'), findsOneWidget);
      expect(find.text('Salary Statements'), findsOneWidget);
      expect(find.text('Salary Slips'), findsOneWidget);
      expect(find.text('Latest Net Pay'), findsOneWidget);
      expect(find.text('AVAILABLE STATEMENTS'), findsOneWidget);
      expect(find.text('1 slip'), findsOneWidget);
      expect(find.text('Nov'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('GENERATED'), findsOneWidget);
      expect(find.text('PS-202611-0047'), findsOneWidget);
      expect(find.text('NOVEMBER 2026'), findsOneWidget);
      expect(find.text('3 / 25'), findsOneWidget);
      expect(find.text('Mode: Online'), findsOneWidget);
      expect(find.text('View Slip'), findsOneWidget);
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Download PDF'));
      await tester.pumpAndSettle();
      expect(downloadedSlips, [
        'https://hrms.luckyenterprise.co/api/payroll/payslips/404/pdf',
      ]);

      await tester.tap(find.text('View Slip'));
      await tester.pumpAndSettle();

      expect(find.byType(PayslipDetailScreen), findsOneWidget);
      expect(find.text('Salary Slip'), findsOneWidget);
      expect(find.text('NOVEMBER 2026 • PS-202611-0047'), findsOneWidget);
      expect(find.text('EMPLOYEE & PAYROLL DETAILS'), findsOneWidget);
      expect(find.text('Attendance & Working Days'), findsOneWidget);
      expect(find.text('Per Day Rate'), findsOneWidget);
      await tester.tap(find.byTooltip('Download PDF'));
      await tester.pumpAndSettle();
      expect(downloadedSlips.length, 2);

      await tester.scrollUntilVisible(
        find.text('Download Salary Slip PDF'),
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Download Salary Slip PDF'), findsOneWidget);

      expect(find.text('NIRAJ RATHOD (#47)'), findsOneWidget);
      expect(find.text('NIRAJR@GMAIL.COM'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Earnings Breakdown'),
        300,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Earnings Breakdown'), findsOneWidget);
      expect(find.text('Basic Salary'), findsWidgets);
      expect(find.text('PETROL'), findsOneWidget);
      expect(find.text('Total Earnings'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Deductions & LOP'),
        300,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Deductions & LOP'), findsOneWidget);
      expect(find.text('LOP Deduction (22 days)'), findsOneWidget);
      expect(find.text('Total Component Deductions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'PayslipDetailScreen renders Stitch layout cleanly at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final slip =
          PayslipRecord.fromJson(_samplePayslipJson(includePayrollRun: true));

      await tester.pumpWidget(
        MaterialApp(
          home: PayslipDetailScreen(
            payslipId: slip.id,
            initialPayslip: slip,
            skipRemoteFetch: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Salary Slip'), findsOneWidget);
      expect(find.text('EMPLOYEE & PAYROLL DETAILS'), findsOneWidget);
      expect(find.text('Attendance & Working Days'), findsOneWidget);
      expect(find.text('Earnings Breakdown'), findsOneWidget);
      expect(find.text('Deductions & LOP'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
      final titleBeforeY = tester.getTopLeft(find.text('Salary Slip')).dy;
      final detailBeforeY =
          tester.getTopLeft(find.text('EMPLOYEE & PAYROLL DETAILS')).dy;

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('Salary Slip')).dy, titleBeforeY);
      expect(
        tester.getTopLeft(find.text('EMPLOYEE & PAYROLL DETAILS')).dy,
        lessThan(detailBeforeY),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('PayslipScreen renders Stitch layout cleanly at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final slip1 = PayslipRecord.fromJson(_samplePayslipJson(includePayrollRun: true));
      final slip2Map = _samplePayslipJson(includePayrollRun: true)
        ..['id'] = 405
        ..['payslip_number'] = 'PS-202610-0047'
        ..['pay_period_start'] = '2026-10-01T00:00:00.000000Z'
        ..['pay_period_end'] = '2026-10-31T00:00:00.000000Z'
        ..['pay_date'] = '2026-11-07T00:00:00.000000Z';
      final slip2 = PayslipRecord.fromJson(slip2Map);
      final slip3Map = _samplePayslipJson(includePayrollRun: true)
        ..['id'] = 406
        ..['payslip_number'] = 'PS-202609-0047'
        ..['pay_period_start'] = '2026-09-01T00:00:00.000000Z'
        ..['pay_period_end'] = '2026-09-30T00:00:00.000000Z'
        ..['pay_date'] = '2026-10-07T00:00:00.000000Z';
      final slip3 = PayslipRecord.fromJson(slip3Map);

      await tester.pumpWidget(
        MaterialApp(
          home: PayslipScreen(
            employeeId: '47',
            initialPayslips: [slip1, slip2, slip3],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Payslips'), findsOneWidget);
      expect(find.text('AVAILABLE STATEMENTS'), findsOneWidget);
      expect(find.text('View Slip'), findsWidgets);
      expect(find.text('Download PDF'), findsWidgets);

      final headerBeforeY = tester.getTopLeft(find.text('Payslips')).dy;
      final sectionBeforeY =
          tester.getTopLeft(find.text('AVAILABLE STATEMENTS')).dy;
      final firstItemBeforeY =
          tester.getTopLeft(find.text('PS-202611-0047')).dy;

      await tester.drag(find.byType(ListView), const Offset(0, -220));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('Payslips')).dy, headerBeforeY);
      expect(
        tester.getTopLeft(find.text('AVAILABLE STATEMENTS')).dy,
        sectionBeforeY,
      );
      expect(
        tester.getTopLeft(find.text('PS-202611-0047')).dy,
        lessThan(firstItemBeforeY),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'PayslipScreen centers loading indicator inside list viewport',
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
          home: PayslipScreen(
            employeeId: '47',
            payslipService: HrmsPayslipService(apiClient: ApiClient(dio: dio)),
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
      expect(loaderCenterRect.height, greaterThan(260.0));

      completer.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen displays Payslips tile', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '47',
                displayName: 'Niraj',
                email: 'nirajr@gmail.com',
              ),
            ),
            initialEmployee: Employee(
              uid: '47',
              id: '47',
              name: 'Niraj',
              email: 'nirajr@gmail.com',
              embeddings: const {},
              registeredAt: DateTime(2026, 12, 26),
            ),
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Payslips'), findsOneWidget);
    });
  });
}
