import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/staff/models/leave_models.dart';
import 'package:omjaycargo/staff/screens/leave_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/hrms_leave_service.dart';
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

HrmsLeaveService _createTestLeaveService(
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
  return HrmsLeaveService(apiClient: ApiClient(dio: dio));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LeaveScreen Stitch UI widget tests', () {
    testWidgets(
        'submits leave application and switches to Stitch Leave History tab',
        (tester) async {
      final submittedApps = <Map<String, dynamic>>[];
      final capturedCalls = <RequestOptions>[];

      final service = _createTestLeaveService((options) async {
        capturedCalls.add(options);
        if (options.path.contains('/leave-types')) {
          return _jsonResponse({
            'status': true,
            'data': [
              {
                'id': 1,
                'name': 'Casual Leave',
                'description': 'CL',
                'max_days_per_year': 6,
                'is_paid': true,
                'color': '#015A91',
                'status': 'active',
              },
              {
                'id': 2,
                'name': 'Unpaid Leave',
                'description': 'UL',
                'max_days_per_year': 10,
                'is_paid': false,
                'color': '#1A222D',
                'status': 'active',
              },
            ],
          });
        }
        if (options.method == 'POST' &&
            options.path.contains('/leave-applications')) {
          submittedApps.add({
            'id': 12,
            'employee_id': 107,
            'leave_type_id': 1,
            'leave_type_name': 'Casual Leave',
            'is_paid': true,
            'start_date': '2026-12-29',
            'end_date': '2026-12-29',
            'days': 1,
            'reason': 'Family function',
            'status': 'approved',
          });
          return _jsonResponse({
            'status': true,
            'message': 'Leave application submitted!',
          });
        }
        return _jsonResponse({
          'status': true,
          'data': submittedApps,
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: LeaveScreen(
            employeeId: '107',
            email: 'staff@gmail.com',
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Test Staff',
                email: 'staff@gmail.com',
              ),
            ),
            leaveService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Leave & Leave History'), findsOneWidget);
      expect(find.text('6 Casual Leaves Available'), findsOneWidget);
      expect(find.text('Apply Leave'), findsOneWidget);
      expect(find.text('Leave History'), findsOneWidget);
      expect(find.text('Total duration: 1 day'), findsOneWidget);
      expect(find.text('New Type'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. Family emergency'),
        'Family function',
      );
      final submitBtn =
          find.widgetWithText(FilledButton, 'Submit Leave Application');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Leave application submitted!'), findsOneWidget);
      expect(find.text('5 Casual Leaves Available'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('LEAVE REQUESTS'), findsOneWidget);
      expect(find.text('1 Request'), findsOneWidget);
      expect(find.text('1 Day'), findsOneWidget);
      expect(find.text('Casual Leave'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('APPROVED'), findsOneWidget);
      expect(find.text('Reason'), findsOneWidget);
      expect(find.text('Family function'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final postCall = capturedCalls.firstWhere((c) => c.method == 'POST');
      expect((postCall.data as Map)['reason'], 'Family function');
    });

    testWidgets(
        'LeaveScreen renders Apply Leave and Leave History cleanly at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final types = [
        const LeaveType(
          id: 1,
          name: 'Casual Leave',
          maxDaysPerYear: 6,
          isPaid: true,
        ),
        const LeaveType(
          id: 2,
          name: 'Unpaid Leave',
          maxDaysPerYear: 10,
          isPaid: false,
        ),
      ];
      final apps = [
        const LeaveApplication(
          id: 1,
          employeeId: '107',
          leaveTypeId: 1,
          leaveTypeName: 'Casual Leave',
          isPaid: true,
          startDate: '2026-12-24',
          endDate: '2026-12-24',
          daysCount: 1,
          reason: 'Personal banking errand',
          status: 'approved',
        ),
        const LeaveApplication(
          id: 2,
          employeeId: '107',
          leaveTypeId: 2,
          leaveTypeName: 'Unpaid Leave',
          isPaid: false,
          startDate: '2026-09-29',
          endDate: '2026-09-30',
          daysCount: 2,
          reason: 'Out of town family travel',
          remarks: 'Reschedule requested',
          status: 'rejected',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: LeaveScreen(
            employeeId: '107',
            email: 'staff@gmail.com',
            initialLeaveTypes: types,
            initialApplications: apps,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Leave & Leave History'), findsOneWidget);
      expect(find.text('5 Casual Leaves Available'), findsOneWidget);
      expect(find.text('Submit Leave Application'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Leave History'));
      await tester.pumpAndSettle();

      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('LEAVE REQUESTS'), findsOneWidget);
      expect(find.text('2 Requests'), findsOneWidget);
      expect(find.text('Casual Leave'), findsOneWidget);
      expect(find.text('Unpaid Leave'), findsOneWidget);
      expect(find.text('APPROVED'), findsOneWidget);
      expect(find.text('REJECTED'), findsOneWidget);
      expect(find.text('29 Sep 2026 → 30 Sep 2026'), findsOneWidget);
      expect(find.text('2 Days'), findsOneWidget);
      expect(find.text('Remark: Reschedule requested'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'LeaveScreen keeps header and section bar fixed while only list scrolls',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final types = [
        const LeaveType(
          id: 1,
          name: 'Casual Leave',
          maxDaysPerYear: 6,
          isPaid: true,
        ),
        const LeaveType(
          id: 2,
          name: 'Unpaid Leave',
          maxDaysPerYear: 10,
          isPaid: false,
        ),
      ];
      final apps = List.generate(
        5,
        (i) => LeaveApplication(
          id: i + 1,
          employeeId: '107',
          leaveTypeId: 1,
          leaveTypeName: 'Leave Entry ${i + 1}',
          isPaid: true,
          startDate: '2026-12-${(24 - i).toString().padLeft(2, '0')}',
          endDate: '2026-12-${(24 - i).toString().padLeft(2, '0')}',
          daysCount: 1,
          reason: 'Reason item ${i + 1}',
          status: 'approved',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LeaveScreen(
            employeeId: '107',
            email: 'staff@gmail.com',
            initialLeaveTypes: types,
            initialApplications: apps,
            initialTabIndex: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headerBeforeY =
          tester.getTopLeft(find.text('Leave & Leave History')).dy;
      final sectionBeforeY = tester.getTopLeft(find.text('LEAVE REQUESTS')).dy;
      final secondItemBeforeY =
          tester.getTopLeft(find.text('Leave Entry 2')).dy;

      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Leave & Leave History')).dy,
        headerBeforeY,
      );
      expect(
        tester.getTopLeft(find.text('LEAVE REQUESTS')).dy,
        sectionBeforeY,
      );
      expect(
        tester.getTopLeft(find.text('Leave Entry 2')).dy,
        lessThan(secondItemBeforeY),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
