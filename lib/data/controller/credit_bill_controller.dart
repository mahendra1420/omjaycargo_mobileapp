import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/models/credit_bill_model.dart';
import 'package:omjaycargo/data/repository/credit_bill_repository.dart';
import 'package:omjaycargo/helpers/helper.dart';

class CreditBillController extends GetxController {
  final CreditBillRepository _creditBillRepository;

  CreditBillController({CreditBillRepository? repository})
      : _creditBillRepository = repository ?? CreditBillRepository();

  var isLoading = false.obs;
  var isInvoiceLoading = false.obs;
  var creditBillResponse = Rxn<CreditBillListResponse>();
  var errorMessage = ''.obs;

  Future<void> creditBill(
    String customerId, {
    String? startDate,
    String? fromDate,
    String? billNo,
    String? pageNo,
  }) async {
    try {
      isLoading(true);
      errorMessage('');
      final response = await _creditBillRepository.creditBillList(
        customerId,
        pageNo: pageNo,
        startDate: startDate,
        billNo: billNo,
        fromDate: fromDate,
      );
      creditBillResponse.value = response;

      final msg = response.message?.toString() ?? '';

      if (response.result == true) {
        Helper.showSnackBar(
          'Success',
          msg.isNotEmpty ? msg : 'Fetched successfully',
          backgroundColor: AppColors.successColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
          duration: const Duration(seconds: 2),
        );
      } else {
        Helper.showSnackBar(
          'Failed',
          msg.isNotEmpty ? msg : 'Unable to fetch invoices',
          backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
        );
      }
    } catch (e) {
      errorMessage(e.toString());
      Helper.showSnackBar(
        'Error',
        errorMessage.value,
        backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
        textColor: AppColors.white,
      );
    } finally {
      isLoading(false);
    }
  }

  /// Calls `/customer/credit_bill_invoice/{id}` to generate the full invoice PDF URL.
  Future<String?> fetchInvoicePdfUrl(Data bill) async {
    final billId = bill.id;
    if (billId == null) {
      final fallback = bill.pdfUrl?.trim();
      if (fallback != null && fallback.isNotEmpty) return fallback;
      Helper.showSnackBar(
        'Error',
        'Invoice link is not available',
        backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
        textColor: AppColors.white,
      );
      return null;
    }

    try {
      isInvoiceLoading(true);
      final response = await _creditBillRepository.getCreditBillInvoice(billId);
      final resolved = response.url?.trim();
      if (response.result == true && resolved != null && resolved.isNotEmpty) {
        return resolved;
      }
      Helper.showSnackBar(
        'Failed',
        response.message?.isNotEmpty == true
            ? response.message!
            : 'Unable to fetch invoice PDF',
        backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
        textColor: AppColors.white,
      );
      return null;
    } catch (e) {
      Helper.showSnackBar(
        'Error',
        e.toString(),
        backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
        textColor: AppColors.white,
      );
      return null;
    } finally {
      isInvoiceLoading(false);
    }
  }
}
