import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/controller/acount_ledger_contoller.dart';
import '../assets/app_assets.dart';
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
            style: TextStyle(
              color: AppColors.black,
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
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade500,
                ),
                floatingLabelBehavior: FloatingLabelBehavior.auto,
                suffixIcon: const Icon(
                  Icons.calendar_today,
                  color: Colors.red,
                  size: 18,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Colors.black, width: 1.2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Colors.black, width: 1.5),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
              style: const TextStyle(fontSize: 14),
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
      appBar: AppBar(
        backgroundColor: AppColors.allScreenBGColor,
        automaticallyImplyLeading: false,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.bookingStatusCompleted,width:2),
            ),
            padding: const EdgeInsets.all(5),
            child: Image.asset(AppAssets.icBackIcon, height: 10, width: 10),
          ),
        ),
        title: Text(
          S.current.account_ledger,
          style: TextStyle(
            color: AppColors.bookingStatusCompleted,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true, // ✅ keeps title in center
      ),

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
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.pink.shade100,
                        blurRadius: 10,
                        spreadRadius: 0,
                        offset: const Offset(0, 0),
                      ),
                    ],
                  ),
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
                              color: Colors.blue.shade900,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'SUBMIT',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.white,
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
              color: Colors.black.withOpacity(0.3),
              child: const Center(
                child: CircularProgressIndicator(color: Colors.blue),
              ),
            )
                : const SizedBox.shrink();
          }),
        ],
      ),
      backgroundColor: Colors.grey.shade100,
    );
  }
}
