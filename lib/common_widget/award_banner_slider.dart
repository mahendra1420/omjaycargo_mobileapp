import 'dart:async';

import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/models/awards_model.dart';

/// Displays award `certificate_url` banners on the Staff Dashboard.
///
/// - Renders nothing when no awards have a valid non-null `certificate_url`.
/// - Renders a static banner when there is a single award.
/// - Renders an auto-sliding carousel with dot indicators when there are
///   multiple awards.
/// - Tapping any banner opens a dialog displaying the award certificate and
///   award details.
class AwardBannerSlider extends StatefulWidget {
  final List<AwardItem> awards;
  final Duration autoSlideInterval;
  final bool autoSlide;
  final double height;
  final EdgeInsetsGeometry padding;

  const AwardBannerSlider({
    super.key,
    required this.awards,
    this.autoSlideInterval = const Duration(seconds: 4),
    this.autoSlide = true,
    this.height = 140,
    this.padding = const EdgeInsets.fromLTRB(8, 0, 8, 6),
  });

  @override
  State<AwardBannerSlider> createState() => _AwardBannerSliderState();
}

class _AwardBannerSliderState extends State<AwardBannerSlider> {
  late final PageController _pageController;
  Timer? _autoSlideTimer;
  int _currentIndex = 0;
  bool _isPreviewOpen = false;

  List<AwardItem> get _validAwards => widget.awards
      .where((item) => item.resolvedCertificateUrl != null)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _configureAutoSlide();
  }

  @override
  void didUpdateWidget(covariant AwardBannerSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = _validAwards.length;
    if (count == 0) {
      _currentIndex = 0;
    } else if (_currentIndex >= count) {
      _currentIndex = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    }
    _configureAutoSlide();
  }

  @override
  void dispose() {
    _stopAutoSlide();
    _pageController.dispose();
    super.dispose();
  }

  void _stopAutoSlide() {
    _autoSlideTimer?.cancel();
    _autoSlideTimer = null;
  }

  void _configureAutoSlide() {
    _stopAutoSlide();
    final count = _validAwards.length;
    if (!widget.autoSlide || count <= 1 || _isPreviewOpen) {
      return;
    }

    _autoSlideTimer = Timer.periodic(widget.autoSlideInterval, (_) {
      if (!mounted || !_pageController.hasClients) return;
      final total = _validAwards.length;
      if (total <= 1) return;
      final nextIndex = (_currentIndex + 1) % total;
      _pageController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
      );
    });
  }

  String? _cleanValue(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed.toLowerCase() == 'null') {
      return null;
    }
    return trimmed;
  }

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String? _formatAwardDate(String? raw) {
    final cleaned = _cleanValue(raw);
    if (cleaned == null) return null;
    final parsed = DateTime.tryParse(cleaned);
    if (parsed == null) return cleaned;
    final day = parsed.day.toString().padLeft(2, '0');
    final month = _months[parsed.month - 1];
    return '$day $month ${parsed.year}';
  }

  Color _statusBadgeColor(String status) {
    switch (status.trim().toLowerCase()) {
      case 'given':
      case 'active':
      case 'completed':
        return AppColors.bookingStatusSettled;
      case 'pending':
        return AppColors.bookingStatusApproved;
      default:
        return AppColors.secoundPrimary;
    }
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.secoundPrimary),
          const SizedBox(width: 8),
          SizedBox(
            width: 108,
            child: Text(
              '$label :',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.secoundPrimary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: AppColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAwardDetailsDialog(
    BuildContext context,
    AwardItem award,
  ) async {
    final imageUrl = award.resolvedCertificateUrl;
    if (imageUrl == null) return;

    final awardTypeName = _cleanValue(award.awardType?.name);
    final employeeName = _cleanValue(award.employee?.name);
    final employeeEmail = _cleanValue(award.employee?.email);
    final awardDate = _formatAwardDate(award.awardDate);
    final gift = _cleanValue(award.gift);
    final monetaryValue = _cleanValue(award.monetaryValue);
    final status = _cleanValue(award.status);
    final description =
        _cleanValue(award.description) ?? _cleanValue(award.awardType?.description);

    _isPreviewOpen = true;
    _stopAutoSlide();

    try {
      await showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.7),
        builder: (dialogContext) => Dialog(
          backgroundColor: AppColors.white,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.secoundPrimary, width: 1.5),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(dialogContext).size.height * 0.84,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.emoji_events_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Award Information',
                            style: TextStyle(
                              color: AppColors.secoundPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (status != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _statusBadgeColor(status)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                color: _statusBadgeColor(status),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        IconButton(
                          tooltip: 'Close',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(
                            Icons.close,
                            color: AppColors.extraDarkBlack,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 210),
                        decoration: BoxDecoration(
                          color: AppColors.windowColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.secoundPrimary
                                .withValues(alpha: 0.15),
                          ),
                        ),
                        child: InteractiveViewer(
                          minScale: 0.8,
                          maxScale: 4.0,
                          child: Image.network(
                            imageUrl,
                            fit: BoxFit.contain,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return const SizedBox(
                                height: 150,
                                child: Center(
                                  child: CircularProgressIndicator(
                                    color: AppColors.secoundPrimary,
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (_, __, ___) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.broken_image_outlined,
                                    size: 38,
                                    color: AppColors.dullBlackColor,
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Unable to load award image',
                                    style: TextStyle(
                                      color: AppColors.dullBlackColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.windowColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (awardTypeName != null)
                            _buildDetailRow(
                              icon: Icons.workspace_premium_outlined,
                              label: 'Award Type',
                              value: awardTypeName,
                            ),
                          if (employeeName != null)
                            _buildDetailRow(
                              icon: Icons.person_outline,
                              label: 'Employee',
                              value: employeeName,
                            ),
                          if (employeeEmail != null)
                            _buildDetailRow(
                              icon: Icons.email_outlined,
                              label: 'Email',
                              value: employeeEmail,
                            ),
                          if (awardDate != null)
                            _buildDetailRow(
                              icon: Icons.calendar_today_outlined,
                              label: 'Award Date',
                              value: awardDate,
                            ),
                          if (gift != null)
                            _buildDetailRow(
                              icon: Icons.card_giftcard_outlined,
                              label: 'Gift',
                              value: gift,
                            ),
                          if (monetaryValue != null)
                            _buildDetailRow(
                              icon: Icons.currency_rupee_outlined,
                              label: 'Value',
                              value: monetaryValue,
                            ),
                          if (description != null)
                            _buildDetailRow(
                              icon: Icons.description_outlined,
                              label: 'Description',
                              value: description,
                            ),
                          if (awardTypeName == null &&
                              employeeName == null &&
                              employeeEmail == null &&
                              awardDate == null &&
                              gift == null &&
                              monetaryValue == null &&
                              description == null)
                            const Text(
                              'No additional award details available.',
                              style: TextStyle(
                                color: AppColors.dullBlackColor,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secoundPrimary,
                          foregroundColor: AppColors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text(
                          'Close',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _isPreviewOpen = false;
      if (mounted) {
        _configureAutoSlide();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _validAwards;
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final hasMultiple = items.length > 1;
    final activeIndex = _currentIndex.clamp(0, items.length - 1);

    return Padding(
      padding: widget.padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: widget.height,
            width: double.infinity,
            child: PageView.builder(
              controller: _pageController,
              itemCount: items.length,
              physics: hasMultiple
                  ? const PageScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              onPageChanged: (index) {
                if (!mounted) return;
                setState(() => _currentIndex = index);
                _configureAutoSlide();
              },
              itemBuilder: (context, index) {
                final award = items[index];
                final imageUrl = award.resolvedCertificateUrl!;
                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: hasMultiple ? 2 : 0,
                  ),
                  child: GestureDetector(
                    onTap: () => _showAwardDetailsDialog(context, award),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.secoundPrimary.withValues(alpha: 0.2),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.network(
                        imageUrl,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            color: AppColors.windowColor,
                            alignment: Alignment.center,
                            child: const CircularProgressIndicator(
                              color: AppColors.secoundPrimary,
                              strokeWidth: 2.5,
                            ),
                          );
                        },
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColors.windowColor,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.broken_image_outlined,
                            color: AppColors.dullBlackColor,
                            size: 36,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (hasMultiple) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(items.length, (index) {
                final isActive = index == activeIndex;
                return GestureDetector(
                  onTap: () {
                    if (!_pageController.hasClients) return;
                    _pageController.animateToPage(
                      index,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeInOut,
                    );
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: isActive ? 20 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isActive
                          ? AppColors.primary
                          : AppColors.extraLightGrey,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}
