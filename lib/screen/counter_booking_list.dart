import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/customer_ui.dart';
import 'package:omjaycargo/helpers/helper.dart';
import '../assets/app_assets.dart';
import '../data/controller/booking_details_controller.dart';
import '../data/shared_preference.dart';
import '../generated/l10n.dart';
import '../helpers/screen_constant.dart';
import 'package:intl/intl.dart';

class CounterBookingList extends StatefulWidget {
  const CounterBookingList({super.key});

  @override
  State<CounterBookingList> createState() => _CounterBookingListState();
}

class _CounterBookingListState extends State<CounterBookingList> {
  final CounterBookingDetailsController counterBookingDetailsController =
  Get.put(CounterBookingDetailsController());
  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _endDateCtrl = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  bool _showSearch = false;

  @override
  void initState() {
    super.initState();
    _initBookingList();
  }

  Future<void> _initBookingList() async {
    final userId = await PreferenceManager.getUserId();
    if (userId != null) {
      await counterBookingDetailsController.bookingDetails(userId.toString());
    }
  }

  Future<void> _pickDate(
      BuildContext context, TextEditingController controller) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      controller.text = DateFormat('yyyy-MM-dd').format(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CustomerColors.scaffoldBg,
      appBar: customerAppBar(
        context,
        title: S.current.counter_booking,
        actions: [
          Center(
            child: CustomerIconBox(
              onTap: () => setState(() => _showSearch = !_showSearch),
              assetIcon: AppAssets.icSearchIcon,
              fallbackIcon: Icons.search,
              tooltip: 'Search',
              margin: const EdgeInsets.only(right: 8),
            ),
          ),
          Center(
            child: CustomerIconBox(
              onTap: () => _showFilterBottomSheet(context),
              assetIcon: AppAssets.icFilterIcon,
              fallbackIcon: Icons.filter_list,
              tooltip: 'Filter',
              margin: const EdgeInsets.only(right: 10),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_showSearch) _buildSearchField(),
            _buildHeaderRow(),
            Helper.verticalSpace(10),
            Expanded(child: Obx(() => _buildBookingList())),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: "Search",
                  filled: true,
                  fillColor: CustomerColors.white,
                  contentPadding:
                  const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                        color: CustomerColors.border, width: 1.5),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                        color: CustomerColors.primaryBlue, width: 2),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                FocusScope.of(context).unfocus();
                final query = _searchController.text.trim();
                final userId = await PreferenceManager.getUserId();
                if (userId != null) {
                  await counterBookingDetailsController.bookingDetails(
                    userId.toString(),
                    search: query.isNotEmpty ? query : null,
                  );
                }
              },
              child: Obx(() {
                final isLoading = counterBookingDetailsController.isLoading.value;
                return Container(
                  width: 100,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CustomerColors.primaryBlue,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: isLoading
                        ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          color: CustomerColors.white, strokeWidth: 2),
                    )
                        : const Text(
                      "SEARCH",
                      style: TextStyle(
                          color: CustomerColors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 15),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
        Helper.verticalSpace(10),
      ],
    );
  }

  Widget _buildHeaderRow() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: CustomerColors.black,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12.0, vertical: 14.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text("Barcode\nNo.",
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: CustomerColors.white,
                    fontSize: 12)),
            Text("Date",
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: CustomerColors.white,
                    fontSize: 12)),
            Text("City",
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: CustomerColors.white,
                    fontSize: 12)),
            Text("Receiver\nName",
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: CustomerColors.white,
                    fontSize: 12)),
            Text("Action",
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: CustomerColors.white,
                    fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingList() {
    final controller = counterBookingDetailsController;

    if (controller.isLoading.value && controller.bookingList.isEmpty) {
      return const Center(
          child: CircularProgressIndicator(color: CustomerColors.primaryBlue));
    }

    if (controller.bookingList.isEmpty) {
      return const Center(
        child: Text("No bookings found.",
            style: TextStyle(fontSize: 16, color: CustomerColors.mutedText)),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (scrollInfo) {
        if (!controller.isLoadingMore.value &&
            controller.hasMoreData.value &&
            scrollInfo.metrics.pixels >=
                scrollInfo.metrics.maxScrollExtent - 100) {
          // Trigger next page
          final userId = PreferenceManager.getUserId();
          if (userId != null) {
            controller.bookingDetails(userId.toString(), isLoadMore: true);
          }        }
        return false;
      },
      child: ListView.builder(
        itemCount: controller.bookingList.length + 1,
        itemBuilder: (context, index) {
          if (index == controller.bookingList.length) {
            return Obx(() => controller.isLoadingMore.value
                ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
                : const SizedBox.shrink());
          }

          final booking = controller.bookingList[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.0),
            child: Container(
              decoration: customerCardDecoration(radius: 10),
              child: Padding(
                padding:
                const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                        child: Text(booking.barcodeNo ?? "-",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 10,
                                color: CustomerColors.textBlack,
                                fontWeight: FontWeight.bold))),
                    Expanded(
                        child: Text(booking.bookingDate ?? "-",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 10,
                                color: CustomerColors.textBlack,
                                fontWeight: FontWeight.bold))),
                    Expanded(
                        child: Text(booking.destinationCity ?? "-",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 10,
                                color: CustomerColors.textBlack,
                                fontWeight: FontWeight.bold))),
                    Expanded(
                        child: Text(booking.receiverName ?? "-",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 10,
                                color: CustomerColors.textBlack,
                                fontWeight: FontWeight.bold))),
                    CustomerIconBox(
                      darkSurface: false,
                      size: 30,
                      iconSize: 16,
                      assetIcon: "assets/icons/ic_eye.png",
                      fallbackIcon: Icons.visibility_outlined,
                      tooltip: 'View Details',
                      onTap: () => Navigator.of(context).pushNamed(
                          AppScreen.counterBookingDetails,
                          arguments: {'booking': booking}),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showFilterBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: CustomerColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text("Filter",
                          style: TextStyle(
                              fontSize: 18,
                              color: CustomerColors.textBlack,
                              fontWeight: FontWeight.w600)),
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        child: const Icon(
                          Icons.close,
                          color: CustomerColors.textBlack,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  const Divider(
                    color: CustomerColors.border,
                    height: 0.5,
                    thickness: 1.5,
                  ),
                  const SizedBox(height: 20),

                  Row(
                      children: [
                        Expanded(child: _buildDateField("Start Date", _startDateCtrl)),
                        Helper.horizontalSpace(10),
                        Expanded(child: _buildDateField("End Date", _endDateCtrl)),
                      ],
                  ),

                  const SizedBox(height: 16),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      // APPLY button
                      SizedBox(
                        width: 120,
                        child: InkWell(
                          onTap: () async {
                            Navigator.pop(context);
                            final userId = await PreferenceManager.getUserId();
                            if (userId != null) {
                              await counterBookingDetailsController.bookingDetails(
                                userId.toString(),
                                startDate: _startDateCtrl.text,
                                toDate: _endDateCtrl.text,
                              );
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: CustomerColors.primaryBlue,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              "APPLY",
                              style: TextStyle(
                                color: CustomerColors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 8),

                      // CLEAR button
                      SizedBox(
                        width: 120,
                        child: InkWell(
                          onTap: () {
                            _startDateCtrl.clear();
                            _endDateCtrl.clear();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: CustomerColors.black,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              "CLEAR",
                              style: TextStyle(
                                color: CustomerColors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDateField(String label, TextEditingController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            color: CustomerColors.textBlack,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 6),

        SizedBox(
          width: 200,
          child: TextField(
            controller: controller,
            readOnly: true,
            onTap: () => _pickDate(context, controller),
            style: const TextStyle(
              fontSize: 13,
              color: CustomerColors.textBlack,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 10,
                horizontal: 12,
              ),
              suffixIcon: const Icon(
                Icons.calendar_today,
                size: 18,
                color: CustomerColors.primaryBlue,
              ),
              hintText: "",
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: CustomerColors.primaryBlue,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
