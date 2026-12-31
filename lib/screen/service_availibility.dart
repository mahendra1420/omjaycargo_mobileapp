import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/customer_ui.dart';
import 'package:omjaycargo/data/controller/service_availbility_controller.dart';
import 'package:omjaycargo/helpers/helper.dart';
import '../data/shared_preference.dart';
import '../generated/l10n.dart';

class ServiceAvailibilityScreen extends StatefulWidget {
  const ServiceAvailibilityScreen({super.key});

  @override
  State<ServiceAvailibilityScreen> createState() =>
      _ServiceAvailibilityScreenState();
}

class _ServiceAvailibilityScreenState extends State<ServiceAvailibilityScreen> {
  TextEditingController pinCodeController = TextEditingController();
  final ServiceAvailbilityController serviceAvailbilityController =
  Get.put(ServiceAvailbilityController());

  String? userId;

  @override
  void initState() {
    super.initState();
    _loadUserAndFetch();
  }

  void _loadUserAndFetch() async {
    final userId = await PreferenceManager.getUserId();
    if (userId != null) {
      await serviceAvailbilityController.serviceAvailbility(userId.toString(), "");
    }
  }

  void _onSearchPressed() async {
    print("in search call ---${pinCodeController.text}");
    if (pinCodeController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a pincode")),
      );
      return;
    }else{
      serviceAvailbilityController.serviceAvailbility(userId.toString(), pinCodeController.text.trim());
    }

    if (userId != null) {
      await serviceAvailbilityController
          .serviceAvailbility(userId!, pinCodeController.text.trim());
    }
  }
  String _formatProductName(String? name) {
    if (name == null || name.isEmpty) return '-';
    final parts = name.trim().split(' ');
    if (parts.length > 1) {
      return '${parts.first}...'; // show first word + ...
    }
    return parts.first; // show full word if single
  }


  @override
  Widget build(BuildContext context) {
    final double horizontalPadding = 16;

    return Scaffold(
      backgroundColor: CustomerColors.scaffoldBg,
      appBar: customerAppBar(context, title: S.current.service_availability),

      body: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 24,
        ),
        child: Obx(() {
          final controller = serviceAvailbilityController;
          final response = controller.serviceAvailbilityResponse.value;

          return Stack(
            children: [
              // ---------- MAIN CONTENT ----------
              SingleChildScrollView(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: TextFormField(
                              controller: pinCodeController,
                              decoration: InputDecoration(
                                hintText: S.current.hint_entre_your_pincode,
                                hintStyle: const TextStyle(
                                  color: CustomerColors.mutedText,
                                ),
                                filled: true,
                                fillColor: CustomerColors.white,
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: CustomerColors.border,
                                    width: 1.5,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: CustomerColors.primaryBlue,
                                    width: 1.8,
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
                        ),
                        Helper.horizontalSpace(10),
                        ElevatedButton(
                          onPressed: _onSearchPressed,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CustomerColors.primaryBlue,
                            foregroundColor: CustomerColors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 26),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            S.current.search,
                            style: const TextStyle(color: CustomerColors.white),
                          ),
                        ),
                      ],
                    ),

                    Helper.verticalSpace(14),

                    const Text(
                      "Available Service List",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: CustomerColors.textBlack,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Helper.verticalSpace(10),

                    // Table Header
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: CustomerColors.black,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              "Service\nName",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: CustomerColors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                S.current.availability,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: CustomerColors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const Expanded(
                            child: Text(
                              "ODA\nApplicable",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: CustomerColors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    Helper.verticalSpace(12),

                    if (response == null || response.data == null || response.data!.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text(
                            "No services available",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: CustomerColors.mutedText,
                            ),
                          ),
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: response.data!.length,
                        itemBuilder: (context, index) {
                          final item = response.data![index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8.0),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 18),
                              decoration: customerCardDecoration(),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,

                                children: [
                                  Text(
                                    _formatProductName(item.productName),
                                    style: const TextStyle(
                                      color: CustomerColors.textBlack,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  Container(
                                    decoration: BoxDecoration(
                                      color: item.availability == 1
                                          ? CustomerColors.primaryBlue
                                          : CustomerColors.black,
                                      borderRadius: const BorderRadius.all(
                                        Radius.circular(5),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2.0),
                                      child: Icon(
                                        item.availability == 1
                                            ? Icons.check
                                            : Icons.close,
                                        color: CustomerColors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: item.availability == 1
                                          ? CustomerColors.primaryBlue
                                          : CustomerColors.black,
                                      borderRadius: const BorderRadius.all(
                                        Radius.circular(5),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2.0),
                                      child: Icon(
                                        item.availability == 1
                                            ? Icons.check
                                            : Icons.close,
                                        color: CustomerColors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),

              // ---------- OVERLAY LOADER ----------
              if (controller.isLoading.value)
                Positioned.fill(
                  child: Container(
                    color: CustomerColors.white.withValues(alpha: 0.5),
                    child: const Center(
                      child: CircularProgressIndicator(
                        color: CustomerColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }
}
