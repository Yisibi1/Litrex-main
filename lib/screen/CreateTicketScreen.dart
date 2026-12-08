import 'package:flutter/material.dart';
import '../main.dart';
import '../network/RestApis.dart';
import '../utils/Extensions/AppButton.dart';
import '../utils/Extensions/Commons.dart';
import '../utils/Extensions/context_extensions.dart';
import '../utils/Extensions/int_extensions.dart';
import '../utils/Extensions/text_styles.dart';
import '../utils/colors.dart';
import 'TicketChatScreen.dart';

class CreateTicketScreen extends StatefulWidget {
  const CreateTicketScreen({super.key});

  @override
  State<CreateTicketScreen> createState() => _CreateTicketScreenState();
}

class _CreateTicketScreenState extends State<CreateTicketScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();

  String _selectedCategory = 'general';
  bool _isSubmitting = false;

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _categories => [
        {'key': 'general', 'label': language.lblCatGeneral, 'icon': Icons.help_outline_rounded},
        {'key': 'technical', 'label': language.lblCatTechnical, 'icon': Icons.build_outlined},
        {'key': 'payment', 'label': language.lblCatPayment, 'icon': Icons.workspace_premium_outlined},
        {'key': 'book_request', 'label': language.lblCatBookRequest, 'icon': Icons.menu_book_rounded},
        {'key': 'account', 'label': language.lblCatAccount, 'icon': Icons.person_outline_rounded},
      ];

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final ticket = await createSupportTicket(
        subject: _subjectController.text.trim(),
        category: _selectedCategory,
        message: _messageController.text.trim(),
      );
      if (!mounted) return;
      toast(language.lblTicketCreated);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => TicketChatScreen(ticket: ticket)),
      );
    } catch (e) {
      if (mounted) toast(e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = appStore.isDarkModeOn;

    return Scaffold(
      backgroundColor: isDark ? scaffoldColorDark : const Color(0xFFF4F6FB),
      appBar: appBarWidget(
        language.lblNewTicket,
        color: primaryColor,
        textColor: Colors.white,
        showBack: true,
        elevation: 0,
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 100),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(language.lblTicketCategory, style: boldTextStyle(size: 15)),
                  12.height,
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _categories.map((cat) {
                      final key = cat['key'] as String;
                      final selected = _selectedCategory == key;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selectedCategory = key),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: selected
                                ? primaryColor
                                : (isDark ? const Color(0xFF1A202C) : Colors.white),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? primaryColor
                                  : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: primaryColor.withValues(alpha: 0.25),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    )
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                cat['icon'] as IconData,
                                size: 17,
                                color: selected ? Colors.white : primaryColor,
                              ),
                              8.width,
                              Text(
                                cat['label'] as String,
                                style: boldTextStyle(
                                  size: 13,
                                  color: selected
                                      ? Colors.white
                                      : (isDark ? Colors.white : const Color(0xFF1E293B)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  24.height,
                  Text(language.lblSubject, style: boldTextStyle(size: 15)),
                  8.height,
                  TextFormField(
                    controller: _subjectController,
                    style: primaryTextStyle(size: 14),
                    validator: (v) {
                      if (v == null || v.trim().length < 3) {
                        return language.lblEnterSubject;
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      hintText: language.lblEnterSubject,
                      hintStyle: secondaryTextStyle(size: 14),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1A202C) : Colors.white,
                      prefixIcon: const Icon(Icons.short_text_rounded, color: Colors.grey),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: primaryColor, width: 1.6),
                      ),
                    ),
                  ),
                  20.height,
                  Text(language.lblMessage, style: boldTextStyle(size: 15)),
                  8.height,
                  TextFormField(
                    controller: _messageController,
                    minLines: 5,
                    maxLines: 9,
                    style: primaryTextStyle(size: 14),
                    validator: (v) {
                      if (v == null || v.trim().length < 5) {
                        return language.lblEnterMessage;
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      hintText: language.lblEnterMessage,
                      hintStyle: secondaryTextStyle(size: 14),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1A202C) : Colors.white,
                      alignLabelWithHint: true,
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: primaryColor, width: 1.6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 20,
            child: SafeArea(
              top: false,
              child: AppButtonWidget(
                text: _isSubmitting ? language.lblSending : language.lblSend,
                color: primaryColor,
                textColor: Colors.white,
                width: context.width(),
                onTap: _isSubmitting ? null : _submit,
                enableScaleAnimation: false,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shapeBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
