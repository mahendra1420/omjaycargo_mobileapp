import 'package:flutter/material.dart';
import 'package:get/get.dart' hide FormData;
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/controller/complain_controller.dart';
import 'package:omjaycargo/data/models/complain_models.dart';
import 'package:omjaycargo/screen/complain_chat_screen.dart';

import '../assets/app_assets.dart';
import '../helpers/screen_constant.dart';

/// Displays the customer's submitted complaints fetched from `/customer/complains`.
class ComplainHistory extends StatefulWidget {
  final ComplainController? controller;

  const ComplainHistory({super.key, this.controller});

  @override
  State<ComplainHistory> createState() => _ComplainHistoryState();
}

class _ComplainHistoryState extends State<ComplainHistory> {
  late final ComplainController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? ComplainController();
    _controller.fetchComplains();
  }

  Future<void> _refresh() => _controller.fetchComplains();

  void _onChatTap(ComplainHistoryItem item) {
    Navigator.of(context)
        .push(
      MaterialPageRoute<void>(
        builder: (_) => ComplainChatScreen(
          complain: item,
          controller: _controller,
        ),
      ),
    )
        .then((_) {
      if (mounted) _refresh();
    });
  }

  void _showDetailsDialog(ComplainHistoryItem item) {
    final imageUrl = item.resolvedImageUrl;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.secoundPrimary, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Complaint Details',
                        style: TextStyle(
                          color: AppColors.secoundPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(
                        Icons.close,
                        color: AppColors.extraDarkBlack,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 16),
                _detailRow('Complain No.', item.complainNo),
                _detailRow('Barcode', item.barcode),
                _detailRow('Status', item.status),
                _detailRow('Type', item.typeName),
                _detailRow('Category', item.categoryName),
                _detailRow('Sub Category', item.subCategoryName),
                if (item.name != null && item.name!.trim().isNotEmpty)
                  _detailRow('Name', item.name),
                _detailRow('Date', item.date),
                _detailRow('Description', item.description),
                if (imageUrl != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Attachment',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.secoundPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 200),
                      color: Colors.grey.shade100,
                      child: Image.network(
                        imageUrl,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return const SizedBox(
                            height: 120,
                            child: Center(
                              child: CircularProgressIndicator(
                                color: AppColors.secoundPrimary,
                                strokeWidth: 2.5,
                              ),
                            ),
                          );
                        },
                        errorBuilder: (_, __, ___) => const Padding(
                          padding: EdgeInsets.all(16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.broken_image_outlined,
                                  color: Colors.grey),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Unable to load image',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secoundPrimary,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String? rawValue) {
    final value = (rawValue == null || rawValue.trim().isEmpty)
        ? '-'
        : rawValue.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              '$label :',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.extraDarkBlack,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.black,
              ),
            ),
          ),
        ],
      ),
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
          'Complaint History',
          style: TextStyle(
            color: AppColors.bookingStatusCompleted,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Obx(() {
        final isLoading = _controller.isHistoryLoading.value;
        final error = _controller.historyError.value;
        final items = _controller.complainHistory;

        if (isLoading && items.isEmpty) {
          return const Center(
            child: CircularProgressIndicator(
              color: AppColors.secoundPrimary,
            ),
          );
        }

        if (error.isNotEmpty && items.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.secoundPrimary,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 80),
                const Icon(
                  Icons.error_outline,
                  color: AppColors.errorColor,
                  size: 44,
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14.5,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secoundPrimary,
                      foregroundColor: AppColors.white,
                    ),
                    onPressed: _refresh,
                    child: const Text('Retry'),
                  ),
                ),
              ],
            ),
          );
        }

        if (items.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.secoundPrimary,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: const [
                SizedBox(height: 120),
                Icon(
                  Icons.inbox_outlined,
                  size: 48,
                  color: Colors.grey,
                ),
                SizedBox(height: 12),
                Text(
                  'No complaints found.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15.5, color: Colors.grey),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: _refresh,
          color: AppColors.secoundPrimary,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final item = items[index];
              return _ComplainHistoryCard(
                item: item,
                onChatTap: () => _onChatTap(item),
                onViewTap: () => _showDetailsDialog(item),
              );
            },
          ),
        );
      }),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.of(context)
              .pushNamed(AppScreen.complainScreen)
              .then((_) {
            if (mounted) _refresh();
          });
        },
        backgroundColor: Colors.red,
        shape: const CircleBorder(),
        child: const Icon(
          Icons.add,
          color: Colors.white,
          size: 28,
        ),
      ),
    );
  }
}

class _ComplainHistoryCard extends StatelessWidget {
  final ComplainHistoryItem item;
  final VoidCallback onChatTap;
  final VoidCallback onViewTap;

  const _ComplainHistoryCard({
    required this.item,
    required this.onChatTap,
    required this.onViewTap,
  });

  @override
  Widget build(BuildContext context) {
    final complainNo = (item.complainNo?.trim().isNotEmpty == true)
        ? item.complainNo!.trim()
        : '-';
    final barcode = (item.barcode?.trim().isNotEmpty == true)
        ? item.barcode!.trim()
        : '-';
    final status = (item.status?.trim().isNotEmpty == true)
        ? item.status!.trim()
        : '-';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.secoundPrimary,
          width: 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10.5),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 8,
                color: AppColors.secoundPrimary,
              ),
              Expanded(
                flex: 11,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _LabelValueText(
                        label: 'Complain No. :',
                        value: complainNo,
                      ),
                      const SizedBox(height: 12),
                      _LabelValueText(
                        label: 'Barcode :',
                        value: barcode,
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1.2,
                color: AppColors.secoundPrimary,
              ),
              Expanded(
                flex: 9,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _LabelValueText(
                        label: 'Status :',
                        value: status,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _ActionIconBox(
                            tooltip: 'Chat',
                            onTap: onChatTap,
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                const Icon(
                                  Icons.sms_rounded,
                                  color: AppColors.primary,
                                  size: 21,
                                ),
                                Positioned(
                                  top: -5,
                                  right: -5,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 14,
                                      minHeight: 14,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: AppColors.secoundPrimary,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${item.chatCount}',
                                      style: const TextStyle(
                                        color: AppColors.white,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.bold,
                                        height: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _ActionIconBox(
                            tooltip: 'View Details',
                            onTap: onViewTap,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Image.asset(
                                'assets/icons/ic_eye.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LabelValueText extends StatelessWidget {
  final String label;
  final String value;

  const _LabelValueText({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.extraDarkBlack,
            ),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: AppColors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionIconBox extends StatelessWidget {
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  const _ActionIconBox({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: AppColors.secoundPrimary,
                width: 1.6,
              ),
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}
