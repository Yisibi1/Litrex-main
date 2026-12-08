import 'package:flutter/material.dart';
import '../main.dart';
import '../model/SupportTicketModel.dart';
import '../network/RestApis.dart';
import '../utils/Extensions/AppButton.dart';
import '../utils/Extensions/Commons.dart';
import '../utils/Extensions/int_extensions.dart';
import '../utils/Extensions/text_styles.dart';
import '../utils/colors.dart';
import 'CreateTicketScreen.dart';
import 'TicketChatScreen.dart';
import 'auth/LoginScreen.dart';

class HelpSupportScreen extends StatefulWidget {
  static String tag = '/HelpSupportScreen';

  const HelpSupportScreen({super.key});

  @override
  HelpSupportScreenState createState() => HelpSupportScreenState();
}

class HelpSupportScreenState extends State<HelpSupportScreen> {
  String _statusFilter = 'all';
  bool _isLoading = true;
  SupportTicketListResponse? _data;

  @override
  void initState() {
    super.initState();
    if (authStore.isLoggedIn) {
      _loadTickets();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadTickets({bool silent = false}) async {
    if (!authStore.isLoggedIn) return;
    if (!silent) setState(() => _isLoading = true);
    try {
      final res = await getSupportTickets(status: _statusFilter);
      if (!mounted) return;
      setState(() {
        _data = res;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      toast(e.toString());
    }
  }

  Future<void> _openCreateTicket() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTicketScreen()),
    );
    _loadTickets(silent: true);
  }

  Future<void> _openTicketChat(SupportTicket ticket) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TicketChatScreen(ticket: ticket)),
    );
    _loadTickets(silent: true);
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

  String _categoryLabel(String cat) {
    switch (cat) {
      case 'technical':
        return language.lblCatTechnical;
      case 'payment':
        return language.lblCatPayment;
      case 'book_request':
        return language.lblCatBookRequest;
      case 'account':
        return language.lblCatAccount;
      default:
        return language.lblCatGeneral;
    }
  }

  String _relativeTime(String raw) {
    final dt = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (dt == null) return raw;
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Şimdi';
    if (diff.inMinutes < 60) return '${diff.inMinutes} dk';
    if (diff.inHours < 24) return '${diff.inHours} sa';
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}';
  }

  Widget _buildLoginGate(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1A202C) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 20, offset: const Offset(0, 8)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.support_agent_rounded, color: primaryColor, size: 36),
              ),
              20.height,
              Text(
                language.lblLoginRequiredForSupport,
                style: boldTextStyle(size: 19),
                textAlign: TextAlign.center,
              ),
              10.height,
              Text(
                language.lblLoginRequiredForSupportDesc,
                style: secondaryTextStyle(size: 14),
                textAlign: TextAlign.center,
              ),
              24.height,
              AppButtonWidget(
                text: language.lblSignInNow,
                color: primaryColor,
                textColor: Colors.white,
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shapeBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => LoginScreen()));
                  if (mounted && authStore.isLoggedIn) {
                    _loadTickets();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, int count, bool isDark) {
    final active = _statusFilter == key;
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: () {
        if (_statusFilter != key) {
          setState(() => _statusFilter = key);
          _loadTickets();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? primaryColor : (isDark ? const Color(0xFF1A202C) : Colors.white),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: active ? primaryColor : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
                style: boldTextStyle(
                  size: 13,
                  color: active ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
            ),
            6.width,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: active
                    ? Colors.white.withValues(alpha: 0.22)
                    : (isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$count',
                style: boldTextStyle(
                  size: 11,
                  color: active ? Colors.white : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTicketCard(SupportTicket ticket, bool isDark) {
    final stColor = _statusColor(ticket.status);

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openTicketChat(ticket),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1A202C) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: ticket.unreadByUser
                ? primaryColor.withValues(alpha: 0.65)
                : (isDark ? Colors.white12 : const Color(0xFFE5EAF2)),
            width: ticket.unreadByUser ? 1.6 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    ticket.ticketCode,
                    style: boldTextStyle(color: primaryColor, size: 12),
                  ),
                ),
                8.width,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: stColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    _statusLabel(ticket.status),
                    style: boldTextStyle(color: stColor, size: 11),
                  ),
                ),
                if (ticket.unreadByUser) ...[
                  8.width,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      language.lblNewReply,
                      style: boldTextStyle(color: Colors.white, size: 10),
                    ),
                  ),
                ],
                const Spacer(),
                Text(_relativeTime(ticket.lastMessageAt), style: secondaryTextStyle(size: 11)),
              ],
            ),
            10.height,
            Text(
              ticket.subject,
              style: boldTextStyle(size: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            4.height,
            Text(
              ticket.lastMessagePreview,
              style: secondaryTextStyle(size: 13),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            12.height,
            Row(
              children: [
                Icon(Icons.folder_outlined, size: 14, color: Colors.grey.shade500),
                5.width,
                Text(_categoryLabel(ticket.category), style: secondaryTextStyle(size: 12)),
                const Spacer(),
                Icon(Icons.chat_bubble_outline_rounded, size: 14, color: Colors.grey.shade500),
                4.width,
                Text('${ticket.messageCount}', style: secondaryTextStyle(size: 12)),
                6.width,
                const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A202C) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE5EAF2)),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.forum_outlined, color: primaryColor, size: 32),
          ),
          16.height,
          Text(language.lblNoTicketsYet, style: boldTextStyle(size: 17), textAlign: TextAlign.center),
          8.height,
          Text(language.lblNoTicketsDesc, style: secondaryTextStyle(size: 13), textAlign: TextAlign.center),
          20.height,
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _openCreateTicket,
            icon: const Icon(Icons.add_rounded, color: Colors.white),
            label: Text(language.lblCreateFirstTicket, style: boldTextStyle(color: Colors.white, size: 14)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = appStore.isDarkModeOn;
    final tickets = _data?.tickets ?? [];

    return Scaffold(
      backgroundColor: isDark ? scaffoldColorDark : const Color(0xFFF4F6FB),
      appBar: appBarWidget(
        language.lblSupportCenter,
        color: primaryColor,
        textColor: Colors.white,
        showBack: true,
        elevation: 0,
      ),
      floatingActionButton: authStore.isLoggedIn
          ? FloatingActionButton.extended(
              backgroundColor: primaryColor,
              onPressed: _openCreateTicket,
              icon: const Icon(Icons.add_comment_rounded, color: Colors.white),
              label: Text(language.lblNewTicket, style: boldTextStyle(color: Colors.white, size: 14)),
            )
          : null,
      body: !authStore.isLoggedIn
          ? _buildLoginGate(isDark)
          : RefreshIndicator(
              color: primaryColor,
              onRefresh: () => _loadTickets(silent: true),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  // Curved Hero Header
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                    decoration: const BoxDecoration(
                      color: primaryColor,
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(28),
                        bottomRight: Radius.circular(28),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(Icons.support_agent_rounded, color: Colors.white, size: 30),
                        ),
                        14.width,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(language.lblGetHelp, style: boldTextStyle(color: Colors.white, size: 18)),
                              4.height,
                              Text(
                                '${_data?.countOpen ?? 0} ${language.lblTicketOpen} • ${_data?.countAnswered ?? 0} ${language.lblTicketAnswered}',
                                style: secondaryTextStyle(color: Colors.white70, size: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  16.height,
                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        _buildFilterChip('all', language.lblTicketAll, _data?.countAll ?? 0, isDark),
                        8.width,
                        _buildFilterChip('open', language.lblTicketOpen, _data?.countOpen ?? 0, isDark),
                        8.width,
                        _buildFilterChip('answered', language.lblTicketAnswered, _data?.countAnswered ?? 0, isDark),
                        8.width,
                        _buildFilterChip('closed', language.lblTicketClosed, _data?.countClosed ?? 0, isDark),
                      ],
                    ),
                  ),
                  16.height,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _isLoading
                        ? const Padding(
                            padding: EdgeInsets.only(top: 60),
                            child: Center(child: CircularProgressIndicator(color: primaryColor)),
                          )
                        : tickets.isEmpty
                            ? _buildEmptyState(isDark)
                            : Column(
                                children: tickets.map((t) => _buildTicketCard(t, isDark)).toList(),
                              ),
                  ),
                ],
              ),
            ),
    );
  }
}
