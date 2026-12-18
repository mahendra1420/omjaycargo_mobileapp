import 'package:flutter/material.dart';
import 'package:get/get.dart' hide FormData;
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/controller/complain_controller.dart';
import 'package:omjaycargo/data/models/complain_models.dart';

/// Complaint chat screen ("Send Message") backed by `/message_chat_list` and `/add_message`.
class ComplainChatScreen extends StatefulWidget {
  final ComplainHistoryItem complain;
  final ComplainController? controller;

  const ComplainChatScreen({
    super.key,
    required this.complain,
    this.controller,
  });

  @override
  State<ComplainChatScreen> createState() => _ComplainChatScreenState();
}

class _ComplainChatScreenState extends State<ComplainChatScreen> {
  late final ComplainController _controller;
  final TextEditingController _messageCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  String get _complainId => (widget.complain.id ?? '').toString();

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? ComplainController();
    _loadMessages();
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    await _controller.fetchMessages(_complainId);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _handleSend() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty || _controller.isSendingMessage.value) return;

    final outcome = await _controller.sendMessage(
      complainId: _complainId,
      message: text,
    );
    if (!mounted) return;

    if (outcome.success) {
      _messageCtrl.clear();
      _scrollToBottom();
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(outcome.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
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
          'Send Message',
          style: TextStyle(
            color: AppColors.bookingStatusCompleted,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: Obx(() {
              final isLoading = _controller.isChatLoading.value;
              final error = _controller.chatError.value;
              final messages = _controller.chatMessages;
              final customerId = _controller.currentCustomerId;

              if (isLoading && messages.isEmpty) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.secoundPrimary,
                  ),
                );
              }

              if (error.isNotEmpty && messages.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.errorColor,
                          size: 40,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          error,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.black),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.secoundPrimary,
                            foregroundColor: AppColors.white,
                          ),
                          onPressed: _loadMessages,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return LayoutBuilder(
                builder: (context, constraints) {
                  return RefreshIndicator(
                    onRefresh: _loadMessages,
                    color: AppColors.secoundPrimary,
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 24).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: messages.map((item) {
                            final isMine = item.isSentByCustomer(customerId);
                            return _ChatBubble(
                              item: item,
                              isMine: isMine,
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
          SafeArea(
            top: false,
            child: Container(
              color: AppColors.allScreenBGColor,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _handleSend(),
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppColors.extraDarkBlack,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Message',
                        hintStyle: const TextStyle(
                          color: Colors.grey,
                          fontSize: 15.5,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF3F4F6),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(
                            color: Colors.grey.shade500,
                            width: 1,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(
                            color: Colors.grey.shade500,
                            width: 1,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: AppColors.secoundPrimary,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Obx(() {
                    final sending = _controller.isSendingMessage.value;
                    return Tooltip(
                      message: 'Send',
                      child: Material(
                        color: AppColors.secoundPrimary,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: sending ? null : _handleSend,
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Center(
                              child: sending
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: AppColors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.send_rounded,
                                      color: AppColors.white,
                                      size: 22,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ComplainMessageItem item;
  final bool isMine;

  const _ChatBubble({
    required this.item,
    required this.isMine,
  });

  @override
  Widget build(BuildContext context) {
    final text = item.message?.trim() ?? '';
    final timestamp = item.date?.trim() ?? '';
    final senderLabel = (!isMine && item.senderName?.trim().isNotEmpty == true)
        ? item.senderName!.trim()
        : null;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.76,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isMine ? AppColors.secoundPrimary : const Color(0xFFFBC2C3),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (senderLabel != null) ...[
                Text(
                  senderLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.secoundPrimary,
                  ),
                ),
                const SizedBox(height: 3),
              ],
              Text(
                text,
                style: TextStyle(
                  fontSize: 14.5,
                  color: isMine ? AppColors.white : AppColors.extraDarkBlack,
                ),
              ),
              if (timestamp.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  timestamp,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isMine ? Colors.white70 : Colors.grey.shade600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
