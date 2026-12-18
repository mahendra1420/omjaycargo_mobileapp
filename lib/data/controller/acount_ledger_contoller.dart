import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/helpers/helper.dart';
import '../models/account_ledger_model.dart';
import '../repository/account_ledger_repository.dart';

class AccountLedgerController extends GetxController {
  final AccountLedgerRepository _accountLedgerRepository;

  AccountLedgerController({AccountLedgerRepository? repository})
      : _accountLedgerRepository = repository ?? AccountLedgerRepository();

  var isLoading = false.obs;
  var accountLedgerResponse = Rxn<AccountLedgerResponse>();
  var errorMessage = ''.obs;

  /// Fetches the customer account ledger for `[fromDate, toDate]` (`yyyy-MM-dd` or `dd-MM-yyyy`).
  Future<void> accountLedger(
    String customerId,
    String fromDate,
    String toDate,
  ) async {
    try {
      isLoading(true);
      errorMessage('');

      final response = await _accountLedgerRepository.accountLedger(
        customerId,
        fromDate,
        toDate,
      );
      accountLedgerResponse.value = response;

      if (response.result == true) {
        final url = response.data?.url;
        if (url != null && url.isNotEmpty) {
          // ✅ Delay slightly to allow loader to hide first
          await Future.delayed(const Duration(milliseconds: 500));
          final ctx = Get.context;
          if (ctx != null && ctx.mounted) {
            Helper.openPdfUrl(ctx, url, bustCache: true);
          }
        }

        Helper.showSnackBar(
          'Success',
          'Fetched successfully',
          backgroundColor: AppColors.successColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
          duration: const Duration(seconds: 2),
        );
      } else {
        Helper.showSnackBar(
          'Failed',
          response.message ?? 'Unable to fetch data',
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
}
