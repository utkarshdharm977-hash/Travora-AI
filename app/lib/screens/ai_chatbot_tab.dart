import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/voice_call_service.dart';
import 'package:tripcraft_ai/widgets/ai_brand_icon.dart';
import 'package:tripcraft_ai/widgets/ai_voice_call_sheet.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class AiChatbotTab extends StatefulWidget {
  const AiChatbotTab({
    super.key,
    required this.currentUser,
    required this.trip,
    required this.expenses,
    required this.packingItems,
    this.bookings = const [],
    this.guides = const [],
    this.backendBaseUrl = '',
    this.httpClient,
    this.onTriggerAiCall,
  });

  final AppUser currentUser;
  final TripPlan trip;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final List<TripBooking> bookings;
  final List<InsiderGuide> guides;
  final String backendBaseUrl;
  final http.Client? httpClient;
  final Future<void> Function()? onTriggerAiCall;

  @override
  State<AiChatbotTab> createState() => _AiChatbotTabState();
}

class _AiChatbotTabState extends State<AiChatbotTab> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<AiChatMessage> _messages = [];
  bool _thinking = false;
  bool _startingAiCall = false;

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  AppAiContext _buildContext() {
    return AppAiContext(
      user: widget.currentUser,
      trip: widget.trip,
      expenses: widget.expenses,
      packingItems: widget.packingItems,
      bookings: widget.bookings,
      guides: widget.guides,
      backendBaseUrl: widget.backendBaseUrl,
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _thinking) return;

    if (preset == null) {
      _inputCtrl.clear();
    }

    setState(() {
      _messages.add(
        AiChatMessage(
          id: 'usr-${DateTime.now().microsecondsSinceEpoch}',
          isUser: true,
          text: text,
          sourceLabel: widget.currentUser.name,
          timestamp: DateTime.now(),
        ),
      );
      _thinking = true;
    });
    _scrollToBottom();

    final reply = await AiAssistantService.ask(
      query: text,
      context: _buildContext(),
      history: _messages,
      client: widget.httpClient,
    );

    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _thinking = false;
    });
    _scrollToBottom();
  }

  Future<void> _handleAiCallTap() async {
    if (_startingAiCall) return;
    setState(() => _startingAiCall = true);
    try {
      if (widget.onTriggerAiCall != null) {
        await widget.onTriggerAiCall!();
        return;
      }

      final session = await VoiceCallService.triggerHybridCall(
        user: widget.currentUser,
        trip: widget.trip,
        callPurpose: 'CUSTOM',
        client: widget.httpClient,
      );
      if (!mounted) return;
      if (session.isInternetCall) {
        await showDialog<VoiceCallSession>(
          context: context,
          barrierDismissible: false,
          builder: (_) => AiVoiceCallDialog(
            initialSession: session,
            httpClient: widget.httpClient,
            localContext: _buildContext(),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _startingAiCall = false);
      }
    }
  }

  Widget _buildFormattedText(String raw, {required Color color}) {
    final spans = <InlineSpan>[];
    final parts = raw.split('**');
    for (var i = 0; i < parts.length; i++) {
      final chunk = parts[i];
      if (chunk.isEmpty) continue;
      spans.add(
        TextSpan(
          text: chunk,
          style: TextStyle(
            color: color,
            fontSize: 13,
            height: 1.45,
            fontWeight: i.isOdd ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      );
    }
    return Text.rich(TextSpan(children: spans));
  }

  Widget _buildEmptyHero(BuildContext context) {
    final city = widget.trip.destination.split(',').first.trim();
    final starters = [
      (
        icon: Icons.account_balance_wallet_outlined,
        title: 'My Trip & Budget',
        prompt: 'What is my active trip itinerary and budget summary?',
        subtitle: 'Live itinerary & spend',
      ),
      (
        icon: Icons.call_split_rounded,
        title: 'Who Owes Whom?',
        prompt: 'Who owes whom in Split & UPI right now?',
        subtitle: 'Instant UPI settlement',
      ),
      (
        icon: Icons.wb_sunny_outlined,
        title: 'Weather in Tokyo',
        prompt: 'Weather in Tokyo',
        subtitle: 'Live global forecast',
      ),
      (
        icon: Icons.public_rounded,
        title: 'Quantum Computing',
        prompt: 'What is Quantum Computing?',
        subtitle: 'Ask any world topic',
      ),
      (
        icon: Icons.shield_outlined,
        title: 'Storm Shield Guide',
        prompt: 'How does Storm Shield work?',
        subtitle: 'Auto weather replan',
      ),
      (
        icon: Icons.security_outlined,
        title: city.isEmpty ? 'Travel Scam Alerts' : '$city Scam Alerts',
        prompt: '${city.isEmpty ? 'India' : city} scam guide',
        subtitle: 'Local safety & fares',
      ),
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const FlipkartStyleAiOrb(size: 64, active: true),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  Text(
                    'Hi ${widget.currentUser.name}, how can I help today?',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 19,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'serif',
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your smart co-pilot for trips, splits, safety & any question beyond.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.2,
                      height: 1.38,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: starters.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.05,
              ),
              itemBuilder: (context, idx) {
                final item = starters[idx];
                return InkWell(
                  onTap: () => _sendMessage(item.prompt),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Icon(item.icon, size: 18, color: AppColors.sage),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 11.4,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                item.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.muted, fontSize: 9.8),
                              ),
                            ],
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
    );
  }

  Widget _buildMessageBubble(AiChatMessage msg) {
    if (msg.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12, left: 48),
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.sage,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(4),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.sage.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              msg.text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.2,
                height: 1.38,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: AppColors.border),
            ),
            alignment: Alignment.center,
            child: const FlipkartStyleAiIcon(size: 18),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFormattedText(msg.text, color: AppColors.ink),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SoftPillBadge(label: msg.sourceLabel, color: AppColors.sage),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: msg.text.replaceAll('**', '')));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text('Answer copied!'),
                                ),
                              );
                            },
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Icon(Icons.copy_rounded, size: 15, color: AppColors.muted),
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => N8nWebhookService.openWhatsAppFallback(
                              phone: widget.currentUser.whatsappPhone,
                              text: msg.text.replaceAll('**', '*'),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Icon(Icons.share_outlined, size: 15, color: AppColors.emerald),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThinkingBubble() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 32),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: AppColors.border),
            ),
            alignment: Alignment.center,
            child: const RotatingFlipkartAiIcon(
              size: 18,
              period: Duration(seconds: 2),
            ),
          ),
          const SizedBox(width: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.sage),
                ),
                SizedBox(width: 9),
                Text(
                  'Thinking...',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.of(context).padding.bottom + 82;

    return Column(
      children: [
        // Compact Floating Chatbot Pill Header + AI Call Button
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFFFFF), Color(0xFFF3F4FF)],
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.22),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RotatingFlipkartAiIcon(size: 18),
                    SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'Travora Universal AI',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_messages.isNotEmpty) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _messages.clear()),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_comment_outlined, size: 14, color: AppColors.sage),
                          SizedBox(width: 4),
                          Text(
                            'New',
                            style: TextStyle(
                              color: AppColors.sageDark,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                FilledButton.icon(
                  key: const Key('ai_tab_voice_call_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sageDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  icon: _startingAiCall
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.call_rounded, size: 14),
                  label: Text(
                    _startingAiCall ? 'Calling...' : 'AI Call',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: _startingAiCall ? null : _handleAiCallTap,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Full-Screen Chat Messages Area
        Expanded(
          child: _messages.isEmpty && !_thinking
              ? _buildEmptyHero(context)
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _messages.length + (_thinking ? 1 : 0),
                  itemBuilder: (context, idx) {
                    if (_thinking && idx == _messages.length) {
                      return _buildThinkingBubble();
                    }
                    return _buildMessageBubble(_messages[idx]);
                  },
                ),
        ),

        // Sticky Chatbot Composer Bar (nothing else below it!)
        Padding(
          padding: EdgeInsets.only(top: 6, bottom: bottomSafe),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 5, 5, 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.sage.withValues(alpha: 0.35)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('ai_chat_input'),
                    controller: _inputCtrl,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendMessage(),
                    style: const TextStyle(color: AppColors.ink, fontSize: 13.5),
                    decoration: const InputDecoration(
                      hintText: 'Ask anything about your trip or the world...',
                      hintStyle: TextStyle(color: AppColors.muted, fontSize: 13),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 9),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  key: const Key('ai_chat_send_button'),
                  onTap: _thinking ? null : () => _sendMessage(),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _thinking ? AppColors.muted : AppColors.sage,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _thinking ? Icons.hourglass_top_rounded : Icons.arrow_upward_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
