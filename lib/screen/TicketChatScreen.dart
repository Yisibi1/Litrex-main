import 'dart:async';
import 'package:flutter/material.dart';
import '../main.dart';
import '../model/SupportTicketModel.dart';
import '../network/RestApis.dart';
import '../utils/Extensions/Commons.dart';
import '../utils/Extensions/context_extensions.dart';
import '../utils/Extensions/int_extensions.dart';
import '../utils/Extensions/text_styles.dart';
import '../utils/colors.dart';

class TicketChatScreen extends StatefulWidget {
  final SupportTicket ticket;

  const TicketChatScreen({super.key, required this.ticket});

  @override
  State<TicketChatScreen> createState() => _TicketChatScreenState();
}

class _TicketChatScreenState extends State<TicketChatScreen> {
  final TextEditingController _replyController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late SupportTicket _ticket;
  List<SupportTicketMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _ticket = widget.ticket;
    _loadDetail(scrollToBottom: true);
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && !_isSending) {
        _loadDetail(silent: true, scrollToBottom: false);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _replyController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail({bool silent = false, bool scrollToBottom = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    try {
      final res = await getSupportTicketDetail(_ticket.id);
      if (!mounted) return;
      final hadMore = res.messages.length > _messages.length;
      setState(() {
        _ticket = res.ticket;
        _messages = res.messages;
        _isLoading = false;
      });
      if (scrollToBottom || hadMore) {
        _scrollToEnd();
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() => _isLoading = false);
        toast(e.toString());
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendReply() async {
    final text = _replyController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      final newMsg = await replySupportTicket(ticketId: _ticket.id, message: text);
      if (!mounted) return;
      _replyController.clear();
      setState(() {
        _messages.add(newMsg);
        _ticket = _ticket.copyWith(
          status: 'open',
          unreadByUser: false,
          messageCount: _messages.length,
          lastMessagePreview: text,
        );
      });
      _scrollToEnd();
    } catch (e) {
      if (mounted) toast(e.toString());
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _confirmCloseTicket() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(language.lblCloseTicket, style: boldTextStyle(size: 18)),
        content: Text(language.lblCloseTicketConfirm, style: secondaryTextStyle(size: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(language.lblCancel, style: primaryTextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(language.lblCloseTicket, style: boldTextStyle(color: Colors.white, size: 13)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await closeSupportTicket(_ticket.id);
      toast(language.lblTicketClosedMsg);
      await _loadDetail(scrollToBottom: true);
    } catch (e) {
      toast(e.toString());
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'answered':
        return const Color(0xFF059669);
      case 'closed':
        return Colors.blueGrey;
      case 'waiting_user':
        return const Color(0xFF7C3AED);
      default:
        return const Color(0xFFD97706);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'answered':
        return language.lblTicketAnswered;
      case 'closed':
        return language.lblTicketClosed;
      default:
        return language.lblTicketOpen;
    }
  }

  String _formatTime(String raw) {
    final dt = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (dt == null) return raw;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dd.$mo $hh:$mm';
  }

  Widget _buildBubble(SupportTicketMessage msg) {
    final isDark = appStore.isDarkModeOn;

    if (msg.senderType == 'system') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${msg.message} • ${_formatTime(msg.createdAt)}',
            style: secondaryTextStyle(size: 11),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final isUser = msg.senderType == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: context.width() * 0.78),
        margin: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 4, bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isUser) ...[
                    Icon(Icons.support_agent_rounded, size: 14, color: primaryColor),
                    4.width,
                  ],
                  Text(
                    isUser
                        ? _formatTime(msg.createdAt)
                        : '${language.lblSupportTeam} • ${_formatTime(msg.createdAt)}',
                    style: secondaryTextStyle(size: 11),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              decoration: BoxDecoration(
                color: isUser
                    ? primaryColor
                    : (isDark ? const Color(0xFF1E2430) : Colors.white),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser
                    ? null
                    : Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isUser ? 0.12 : 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Text(
                msg.message,
                style: primaryTextStyle(
                  color: isUser ? Colors.white : (isDark ? Colors.white : const Color(0xFF0F172A)),
                  size: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = appStore.isDarkModeOn;
    final stColor = _statusColor(_ticket.status);

    return Scaffold(
      backgroundColor: isDark ? scaffoldColorDark : const Color(0xFFF4F6FB),
      appBar: AppBar(
        backgroundColor: primaryColor,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(_ticket.ticketCode, style: boldTextStyle(color: Colors.white, size: 15)),
                8.width,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: stColor.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _statusLabel(_ticket.status),
                    style: boldTextStyle(color: Colors.white, size: 10),
                  ),
                ),
              ],
            ),
            2.height,
            Text(
              _ticket.subject,
              style: secondaryTextStyle(color: Colors.white70, size: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (_ticket.status != 'closed')
            IconButton(
              icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
              tooltip: language.lblCloseTicket,
              onPressed: _confirmCloseTicket,
            ),
        ],
      ),
      body: Column(
        children: [
          if (_ticket.status == 'closed')
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: isDark ? Colors.blueGrey.withValues(alpha: 0.25) : const Color(0xFFE2E8F0),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: Colors.blueGrey),
                  8.width,
                  Expanded(
                    child: Text(
                      language.lblTicketClosedHint,
                      style: secondaryTextStyle(size: 12),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : RefreshIndicator(
                    color: primaryColor,
                    onRefresh: () => _loadDetail(silent: true),
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                      itemCount: _messages.length,
                      itemBuilder: (_, idx) => _buildBubble(_messages[idx]),
                    ),
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141821) : Colors.white,
                border: Border(top: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFE5EAF2))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _replyController,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      style: primaryTextStyle(size: 14),
                      decoration: InputDecoration(
                        hintText: language.lblTypeYourReply,
                        hintStyle: secondaryTextStyle(size: 14),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1E2430) : const Color(0xFFF4F6FB),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  10.width,
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: _isSending ? null : _sendReply,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                        elevation: 2,
                      ),
                      child: _isSending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
