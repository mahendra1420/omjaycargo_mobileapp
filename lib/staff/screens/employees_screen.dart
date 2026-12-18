// lib/screens/employees_screen.dart
//
// Shows the logged-in employee's online profile & face embedding status from
// Cloud Firestore, with an option to delete their account & face data.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../screen/login.dart' as app_login;
import '../models/employee.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../widgets/staff_ui.dart';
import 'register_screen.dart';

class EmployeesScreen extends StatefulWidget {
  final Employee? initialEmployee;
  final AuthService? authService;
  final FirestoreService? firestoreService;

  const EmployeesScreen({
    super.key,
    this.initialEmployee,
    this.authService,
    this.firestoreService,
  });

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  late final AuthService _auth;
  late final FirestoreService _firestore;

  Employee? _employee;
  bool _loading = true;
  bool _deleting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ?? AuthService();
    _firestore = widget.firestoreService ?? FirestoreService();

    if (widget.initialEmployee != null) {
      _employee = widget.initialEmployee;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final user = _auth.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _error = 'Not signed in.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final emp = await _firestore.getEmployeeByUid(user.uid);
      if (!mounted) return;
      setState(() {
        _employee = emp;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load profile: $e';
      });
    }
  }

  Future<void> _confirmDelete() async {
    final emp = _employee;
    if (emp == null || _deleting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account & Face Data'),
        content: Text(
          'Are you sure you want to delete ${emp.name} (${emp.id})?\n\n'
          'This removes your online profile, stored face embeddings, and login account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _deleting = true);
    try {
      await _auth.deleteCurrentAccount(firestoreService: _firestore);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => app_login.LoginScreen()),
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Delete failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final emp = _employee;

    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: omJayStaffAppBar(
        context,
        title: 'My Profile & Face Data',
        actions: [
          OmJayIconBox(
            onTap: _load,
            fallbackIcon: Icons.refresh,
            iconColor: AppColors.secoundPrimary,
            tooltip: 'Refresh',
            margin: const EdgeInsets.only(right: 12),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: OmJayBottomAccentCard(
                      accentColor: AppColors.errorColor,
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  ),
                )
              : emp == null
                  ? const Center(
                      child: Text(
                        'Employee profile not found.',
                        style: TextStyle(color: AppColors.dullBlackColor),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        OmJayBottomAccentCard(
                          accentColor: AppColors.secoundPrimary,
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor: AppColors.secoundPrimary
                                    .withValues(alpha: 0.12),
                                child: const Icon(
                                  Icons.person,
                                  size: 38,
                                  color: AppColors.secoundPrimary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                emp.name,
                                style: const TextStyle(
                                  color: AppColors.secoundPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Employee ID: ${emp.id}',
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (emp.email != null &&
                                  emp.email!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  emp.email!,
                                  style: const TextStyle(
                                    color: AppColors.dullBlackColor,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                'Registered: ${DateFormat("d MMM y").format(emp.registeredAt)}',
                                style: const TextStyle(
                                  color: AppColors.dullBlackColor,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        OmJayLeftAccentCard(
                          accentColor: emp.embeddings.isEmpty
                              ? AppColors.primary
                              : AppColors.bookingStatusSettled,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: (emp.embeddings.isEmpty
                                      ? AppColors.primary
                                      : AppColors.bookingStatusSettled)
                                  .withValues(alpha: 0.12),
                              child: Icon(
                                emp.embeddings.isEmpty
                                    ? Icons.face_retouching_off
                                    : Icons.cloud_done_outlined,
                                color: emp.embeddings.isEmpty
                                    ? AppColors.primary
                                    : AppColors.bookingStatusSettled,
                              ),
                            ),
                            title: const Text(
                              'Face Embeddings',
                              style: TextStyle(
                                color: AppColors.secoundPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              emp.embeddings.isEmpty
                                  ? 'No embeddings stored'
                                  : '${emp.embeddings.length} angles saved (${emp.embeddings.keys.join(", ")})',
                              style: const TextStyle(
                                color: AppColors.darkBlack,
                                fontSize: 13,
                              ),
                            ),
                            trailing: (kDebugMode || emp.embeddings.isEmpty)
                                ? FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.secoundPrimary,
                                      foregroundColor: AppColors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onPressed: () async {
                                      final updated = await Navigator.push<bool>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => RegisterScreen(
                                            keepCurrentSession: true,
                                            existingEmployee: emp,
                                          ),
                                        ),
                                      );
                                      if (updated == true && mounted) {
                                        await _load();
                                      }
                                    },
                                    child: Text(
                                      emp.embeddings.isEmpty ? 'Enroll' : 'Update',
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: 24),
                        OutlinedButton.icon(
                          onPressed: _deleting ? null : _confirmDelete,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.errorColor,
                            side: const BorderSide(
                              color: AppColors.errorColor,
                              width: 1.5,
                            ),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: _deleting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.errorColor,
                                  ),
                                )
                              : const Icon(Icons.delete_outline),
                          label: const Text(
                            'Delete My Account & Face Data',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
    );
  }
}
