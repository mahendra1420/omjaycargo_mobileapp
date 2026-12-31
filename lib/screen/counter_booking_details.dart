import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/customer_ui.dart';
import 'package:omjaycargo/helpers/helper.dart';
import '../generated/l10n.dart';

class CounterBookingDetails extends StatefulWidget {
  final dynamic booking; // Expecting BookinDetailsData object

  const CounterBookingDetails({super.key, this.booking});

  @override
  State<CounterBookingDetails> createState() => _CounterBookingDetailsState();
}

class _CounterBookingDetailsState extends State<CounterBookingDetails> {
  @override
  Widget build(BuildContext context) {
    final booking = widget.booking; // short alias

    return Scaffold(
      backgroundColor: CustomerColors.scaffoldBg,
      appBar: customerAppBar(context, title: S.current.counter_booking_view),

      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12,vertical: 8),
        child: Column(
          children: [

            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: customerCardDecoration(),
              child: Column(
                children: [
                  // 🔹 Booking Info Section
                  _buildSectionTitle("Barcode No.", booking?.barcodeNo),

                  _buildDetailsSection(
                    leftColumn: [
                      LabelValueWidget(label: S.current.payment_type, value: booking?.paymentType ?? "-"),
                      LabelValueWidget(label: S.current.zone_type, value: booking?.zoneType ?? "-"),
                      LabelValueWidget(label: S.current.product, value: booking?.productName ?? "-"),
                      LabelValueWidget(label: S.current.reference_no, value: booking?.referenceNo ?? "-"),
                      LabelValueWidget(label: S.current.length, value: booking?.length?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.height, value: booking?.hight?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.pieces, value: booking?.pieces?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.recv_mob_no, value: booking?.receiverMobileNo ?? "-"),
                      LabelValueWidget(label: S.current.sender_name, value: booking?.senderName ?? "-"),
                      LabelValueWidget(label: S.current.sender_address, value: booking?.senderAddress ?? "-"),
                      LabelValueWidget(label: S.current.remark, value: booking?.remark ?? "-"),
                    ],
                    rightColumn: [
                      LabelValueWidget(label: S.current.customer_name, value: booking?.customerName ?? "-"),
                      LabelValueWidget(label: S.current.dest_country_pincode, value: booking?.destinationPincode ?? "-"),
                      LabelValueWidget(label: S.current.doc_type, value: booking?.docType ?? "-"),
                      LabelValueWidget(label: S.current.booking_date, value: booking?.bookingDate ?? "-"),
                      LabelValueWidget(label: S.current.weight_kg, value: booking?.weight?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.width, value: booking?.width?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.additional, value: booking?.additional?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.recv_pincode, value: booking?.receiverPincode ?? "-"),
                      LabelValueWidget(label: S.current.is_cod, value: booking?.isCod ?? "-"),
                      LabelValueWidget(label: S.current.receiver_name, value: booking?.receiverName ?? "-"),
                      LabelValueWidget(label: S.current.receiver_address, value: booking?.receiverAddress ?? "-"),
                    ],
                  ),
                ],
              ),
            ),



            Helper.verticalSpace(10),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: customerCardDecoration(),
              child:Column(
                children: [
                  // 🔹 Charges Section
                  _buildSectionTitle(S.current.applied_rate_charges, ""),
                  _buildDetailsSection(
                    leftColumn: [
                      LabelValueWidget(label: S.current.declared_value, value: booking?.declareValue?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.pod_charge, value: booking?.podCharge?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.cof, value: booking?.insurancePercentage ?? "-"),
                      LabelValueWidget(label: S.current.total_custom_charge, value: booking?.insuranceAmt?.toString() ?? "-"),
                    ],
                    rightColumn: [
                      LabelValueWidget(label: S.current.courier_charge, value: booking?.courierCharge?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.delivery_charge, value: booking?.cODCharge?.toString() ?? "-"),
                      LabelValueWidget(label: S.current.cof_amt, value: booking?.insuranceAmt?.toString() ?? "-"),
                    ],
                  ),
                ],
              ),
            ),



            Helper.verticalSpace(10),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: customerCardDecoration(),
              child:Column(
                children: [
                  _buildSectionTitle("${S.current.sub_total_1} ${booking?.subTotal1 ?? '-'}", ""),
                  _buildDetailsSection(
                    leftColumn: [
                      LabelValueWidget(label: S.current.fuel_surcharge, value: booking?.fuelSurchargePercentage?.toString() ?? "-"),
                    ],
                    rightColumn: [
                      LabelValueWidget(label: S.current.fuel_surcharge_amt, value: booking?.fuelSurchargeAmt?.toString() ?? "-"),
                    ],
                  ),
                  _buildSectionTitle("${S.current.sub_total_2} ${booking?.subTotal2 ?? '-'}", ""),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  LabelValueWidget(label: S.current.s_gst, value: booking?.sGSTPercentage ?? "-"),
                                  LabelValueWidget(label: S.current.s_gst_amt, value: booking?.sGSTAmt?.toString() ?? "-"),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  LabelValueWidget(label: S.current.c_gst, value: booking?.cGSTPercentage ?? "-"),
                                  LabelValueWidget(label: S.current.c_gst_amt, value: booking?.cGSTAmt?.toString() ?? "-"),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  LabelValueWidget(label: S.current.i_gst, value: booking?.iGSTPercentage ?? "-"),
                                  LabelValueWidget(label: S.current.i_gst_amt, value: booking?.iGSTAmt?.toString() ?? "-"),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Helper.verticalSpace(8),
                        Row(
                          children: [
                            Expanded(
                              child: LabelValueWidget(label: S.current.total_tax, value: booking?.totalTax?.toString() ?? "-"),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LabelValueWidget(label: S.current.total_amt, value: booking?.totalBookingAmt?.toString() ?? "-"),
                            ),
                          ],
                        ),
                      ],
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

  /// Section title with optional subtitle
  Widget _buildSectionTitle(String title, String? value) {
    final subtitle = value?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        children: [
          Center(
            child: Text(
              title,
              style: const TextStyle(
                color: CustomerColors.primaryBlue,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (subtitle.isNotEmpty)
            Center(
              child: Text(
                subtitle,
                style: const TextStyle(
                  color: CustomerColors.textBlack,
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A reusable 2-column layout for booking details
  Widget _buildDetailsSection({
    required List<Widget> leftColumn,
    required List<Widget> rightColumn,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: CustomerColors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: leftColumn)),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rightColumn)),
        ],
      ),
    );
  }
}

class LabelValueWidget extends StatelessWidget {
  final String label;
  final String value;

  const LabelValueWidget({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: CustomerColors.primaryBlue,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: CustomerColors.textBlack,
              fontSize: 14,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
