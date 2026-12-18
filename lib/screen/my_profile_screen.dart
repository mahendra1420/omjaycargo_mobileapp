import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/repository/user_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';

/// Customer My Profile screen matching the design with read-only account info
/// and password change inputs.
class MyProfileScreen extends StatefulWidget {
  final String? nameOverride;
  final String? phoneOverride;
  final String? emailOverride;
  final UserRepository? userRepository;
  final String Function()? customerIdProvider;
  final Future<({bool success, String message})> Function(
    String password,
    String confirmPassword,
  )? onChangePassword;

  const MyProfileScreen({
    super.key,
    this.nameOverride,
    this.phoneOverride,
    this.emailOverride,
    this.userRepository,
    this.customerIdProvider,
    this.onChangePassword,
  });

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmPasswordCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;

  late final String _name;
  late final String _phone;
  late final String _email;

  @override
  void initState() {
    super.initState();
    final rawName = widget.nameOverride ?? PreferenceManager.getFirstName();
    final rawPhone = widget.phoneOverride ?? PreferenceManager.getPhoneNumber();
    final rawEmail = widget.emailOverride ?? PreferenceManager.getEmail();

    _name = rawName.trim().isNotEmpty ? rawName.trim() : '-';
    _phone = rawPhone.trim().isNotEmpty ? rawPhone.trim() : '-';
    _email = rawEmail.trim().isNotEmpty ? rawEmail.trim() : '-';
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool isSuccess = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isSuccess ? AppColors.successColor : AppColors.errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _handleChangePassword() async {
    final password = _passwordCtrl.text.trim();
    final confirmPassword = _confirmPasswordCtrl.text.trim();

    if (password.isEmpty) {
      _showSnack('Please enter password');
      return;
    }
    if (confirmPassword.isEmpty) {
      _showSnack('Please enter confirm password');
      return;
    }
    if (password != confirmPassword) {
      _showSnack('Password and confirm password do not match');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final ({bool success, String message}) result;
      if (widget.onChangePassword != null) {
        result = await widget.onChangePassword!(password, confirmPassword);
      } else {
        final customerId = (widget.customerIdProvider != null
                ? widget.customerIdProvider!()
                : PreferenceManager.getUserId().toString())
            .trim();
        if (customerId.isEmpty || customerId == '0') {
          if (!mounted) return;
          _showSnack('Customer session expired. Please login again.');
          return;
        }
        final repository = widget.userRepository ?? UserRepository();
        final apiRes = await repository.changePassword(
          customerId: customerId,
          password: password,
          confirmPassword: confirmPassword,
        );
        result = (
          success: apiRes.result == true,
          message: apiRes.message?.isNotEmpty == true
              ? apiRes.message!
              : (apiRes.result == true
                  ? 'Password changed successfully.'
                  : 'Unable to change password'),
        );
      }

      if (!mounted) return;
      _showSnack(result.message, isSuccess: result.success);
      if (result.success) {
        _passwordCtrl.clear();
        _confirmPasswordCtrl.clear();
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString());
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Widget _circularRedIcon(IconData icon) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.primary, width: 1.1),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 14, color: AppColors.primary),
    );
  }

  Widget _cardContainer({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.pink.shade50,
            blurRadius: 14,
            spreadRadius: 4,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _fieldLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.secoundPrimary,
        fontSize: 15.5,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _readOnlyField({
    required String label,
    required IconData icon,
    required String value,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.secoundPrimary, width: 1.4),
          ),
          child: Row(
            children: [
              _circularRedIcon(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.black,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _passwordField({
    required String label,
    required String hintText,
    required TextEditingController controller,
    required bool obscureText,
    required VoidCallback onToggleVisibility,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: obscureText,
          style: const TextStyle(fontSize: 15, color: AppColors.black),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(
              color: Colors.black54,
              fontSize: 14.5,
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 14, right: 12),
              child: _circularRedIcon(Icons.lock_outline),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 46,
              minHeight: 24,
            ),
            suffixIcon: IconButton(
              tooltip: obscureText ? 'Show password' : 'Hide password',
              icon: Icon(
                obscureText ? Icons.visibility : Icons.visibility_off,
                size: 20,
                color: Colors.grey.shade600,
              ),
              onPressed: onToggleVisibility,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AppColors.secoundPrimary,
                width: 1.4,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AppColors.secoundPrimary,
                width: 1.8,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: AppBar(
        backgroundColor: AppColors.allScreenBGColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.bookingStatusCompleted,
                width: 2,
              ),
            ),
            padding: const EdgeInsets.all(5),
            child: Image.asset(AppAssets.icBackIcon, height: 10, width: 10),
          ),
        ),
        title: const Text(
          'My Profile',
          style: TextStyle(
            color: AppColors.bookingStatusCompleted,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          children: [
            _cardContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _readOnlyField(
                    label: 'Name',
                    icon: Icons.contact_mail_outlined,
                    value: _name,
                  ),
                  const SizedBox(height: 16),
                  _readOnlyField(
                    label: 'Phone',
                    icon: Icons.phone_in_talk_outlined,
                    value: _phone,
                  ),
                  const SizedBox(height: 16),
                  _readOnlyField(
                    label: 'Email',
                    icon: Icons.mail_outline,
                    value: _email,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _cardContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _passwordField(
                    label: 'password',
                    hintText: 'Enter Password',
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    onToggleVisibility: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                  ),
                  const SizedBox(height: 16),
                  _passwordField(
                    label: 'Confirm Password',
                    hintText: 'Enter Confirm Password',
                    controller: _confirmPasswordCtrl,
                    obscureText: _obscureConfirmPassword,
                    onToggleVisibility: () {
                      setState(
                        () =>
                            _obscureConfirmPassword = !_obscureConfirmPassword,
                      );
                    },
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _handleChangePassword,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : const Text(
                              'CHANGE PASSWORD',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
