// lib/services/storage_service.dart
//
// Stores employees and clock-in records as JSON in shared_preferences.

import 'package:shared_preferences/shared_preferences.dart';

import '../models/clock_in_record.dart';
import '../models/employee.dart';

class StorageService {
  static const _kEmployees = 'employees_v1';
  static const _kClockIns = 'clock_ins_v1';

  // ───────────── Employees ─────────────

  Future<List<Employee>> loadEmployees() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kEmployees);
    if (raw == null || raw.isEmpty) return [];
    return Employee.listFromJson(raw);
  }

  Future<void> saveEmployees(List<Employee> employees) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmployees, Employee.listToJson(employees));
  }

  Future<bool> isEmployeeIdTaken(String id) async {
    final employees = await loadEmployees();
    return employees.any((e) => e.id == id);
  }

  /// Case-insensitive duplicate check used during registration to avoid
  /// ambiguous IDs like "EMP001" and "emp001".
  Future<bool> isEmployeeIdTakenIgnoringCase(String id) async {
    final normalized = id.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final employees = await loadEmployees();
    return employees.any((e) => e.id.trim().toLowerCase() == normalized);
  }

  Future<void> addEmployee(Employee employee) async {
    final employees = await loadEmployees();
    if (employees.any((e) => e.id == employee.id)) {
      throw Exception('Employee ID "${employee.id}" already exists.');
    }
    employees.add(employee);
    await saveEmployees(employees);
  }

  Future<void> removeEmployee(String employeeId) async {
    final employees = await loadEmployees();
    employees.removeWhere((e) => e.id == employeeId);
    await saveEmployees(employees);
  }

  Future<Employee?> findEmployee(String employeeId) async {
    final employees = await loadEmployees();
    for (final employee in employees) {
      if (employee.id == employeeId) return employee;
    }
    return null;
  }

  /// Looks up an employee by trimmed ID, matching exact ID first and falling
  /// back to a case-insensitive match so "emp001" resolves to "EMP001".
  Future<Employee?> findEmployeeFlexible(String employeeId) async {
    final trimmed = employeeId.trim();
    if (trimmed.isEmpty) return null;
    final employees = await loadEmployees();
    for (final employee in employees) {
      if (employee.id == trimmed) return employee;
    }
    final lower = trimmed.toLowerCase();
    for (final employee in employees) {
      if (employee.id.trim().toLowerCase() == lower) return employee;
    }
    return null;
  }

  // ───────────── Clock-in records ─────────────

  Future<List<ClockInRecord>> loadClockIns() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kClockIns);
    if (raw == null || raw.isEmpty) return [];
    return ClockInRecord.listFromJson(raw);
  }

  Future<void> saveClockIns(List<ClockInRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kClockIns, ClockInRecord.listToJson(records));
  }

  /// Returns the existing record if the employee has already clocked in on [now]'s
  /// calendar date; otherwise saves a new record and returns null.
  Future<ClockInRecord?> tryClockIn({
    String uid = '',
    required String employeeId,
    required String employeeName,
    DateTime? now,
  }) async {
    final records = await loadClockIns();
    final currentTime = now ?? DateTime.now();
    for (final record in records) {
      if ((record.employeeId == employeeId ||
              (uid.isNotEmpty && record.uid == uid)) &&
          record.clockedAt.year == currentTime.year &&
          record.clockedAt.month == currentTime.month &&
          record.clockedAt.day == currentTime.day) {
        return record;
      }
    }

    final newRecord = ClockInRecord(
      uid: uid,
      employeeId: employeeId,
      employeeName: employeeName,
      clockedAt: currentTime,
    );
    records.add(newRecord);
    await saveClockIns(records);
    return null;
  }

  Future<List<ClockInRecord>> loadClockInsNewestFirst() async {
    final records = await loadClockIns();
    records.sort((a, b) => b.clockedAt.compareTo(a.clockedAt));
    return records;
  }
}
