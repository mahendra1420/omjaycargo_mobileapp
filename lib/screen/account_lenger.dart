import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/customer_ui.dart';
import 'package:omjaycargo/data/controller/acount_ledger_contoller.dart';
import '../data/shared_preference.dart';
import '../generated/l10n.dart';
import '../helpers/app_constant.dart';

class AccountLedgerScreen extends StatefulWidget {
  const AccountLedgerScreen({Key? key}) : super(key: key);

  @override
  State<AccountLedgerScreen> createState() => _AccountLedgerScreenState();
}

class _AccountLedgerScreenState extends State<AccountLedgerScreen> {
  final TextEditingController startDateCtrl = TextEditingController();
  final TextEditingController endDateCtrl = TextEditingController();

  final AccountLedgerController accountLedgerController =
      Get.put(AccountLedgerController());

  static DateTime? _parseDisplayDate(String value) {
    final match = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(value.trim());
    if (match == null) return null;
    final day = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final year = int.parse(match.group(3)!);
    return DateTime(year, month, day);
  }

  Future<void> _pickDate(
    BuildContext context,
    TextEditingController controller,
  ) async {
    // Initialize locale data before formatting
    await initializeDateFormatting();
    if (!context.mounted) return;

    final dateFormat = DateFormat(Constant.commonDateFormat);
    DateTime initialDate = DateTime.now();
    if (controller.text.isNotEmpty) {
      try {
        initialDate = dateFormat.parseStrict(controller.text);
      } catch (_) {
        // Fall back to today when the existing text cannot be parsed.
      }
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      controller.text = dateFormat.format(picked);
    }
  }

  Widget _buildDateField({
    required BuildContext context,
    required String label,
    required TextEditingController controller,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: CustomerColors.textBlack,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(
            height: 36,
            child: TextFormField(
              controller: controller,
              readOnly: true,
              onTap: () => _pickDate(context, controller),
              decoration: InputDecoration(
                hintText: Constant.commonDateFormat,
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: CustomerColors.mutedText,
                ),
                floatingLabelBehavior: FloatingLabelBehavior.auto,
                suffixIcon: const Icon(
                  Icons.calendar_today,
                  color: CustomerColors.primaryBlue,
                  size: 18,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: CustomerColors.border,
                    width: 1.4,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: CustomerColors.primaryBlue,
                    width: 1.6,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
              style: const TextStyle(
                fontSize: 14,
                color: CustomerColors.textBlack,
              ),
            ),
          ),
        ],
      ),
    );
  }


  @override
  void dispose() {
    startDateCtrl.dispose();
    endDateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double horizontalPadding = 16;

    return Scaffold(
      appBar: customerAppBar(context, title: S.current.account_ledger),
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 24,
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: customerCardDecoration(),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _buildDateField(
                            context: context,
                            label: S.current.start_date,
                            controller: startDateCtrl,
                          ),
                          const SizedBox(width: 12),
                          _buildDateField(
                            context: context,
                            label: S.current.end_date,
                            controller: endDateCtrl,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 35,
                        width: 95,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            if (startDateCtrl.text.isEmpty ||
                                endDateCtrl.text.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please select both dates'),
                                ),
                              );
                              return;
                            }
                            final startDate = _parseDisplayDate(
                              startDateCtrl.text,
                            );
                            final endDate = _parseDisplayDate(
                              endDateCtrl.text,
                            );
                            if (startDate != null &&
                                endDate != null &&
                                startDate.isAfter(endDate)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Start date cannot be after end date',
                                  ),
                                ),
                              );
                              return;
                            }
                            final userId = PreferenceManager.getUserId();
                            accountLedgerController.accountLedger(
                              userId.toString(),
                              startDateCtrl.text,
                              endDateCtrl.text,
                            );
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: CustomerColors.primaryBlue,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'SUBMIT',
                              style: TextStyle(
                                fontSize: 14,
                                color: CustomerColors.white,
                                fontWeight: FontWeight.w600,
                              ),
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
          // ✅ Overlay loader
          Obx(() {
            return accountLedgerController.isLoading.value
                ? Container(
                    color: Colors.black.withValues(alpha: 0.3),
                    child: const Center(
                      child: CircularProgressIndicator(
                        color: CustomerColors.primaryBlue,
                      ),
                    ),
                  )
                : const SizedBox.shrink();
          }),
        ],
      ),
      backgroundColor: CustomerColors.scaffoldBg,
    );
  }
}
