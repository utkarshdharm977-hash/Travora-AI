import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/scam_rag_engine.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class RagTab extends StatefulWidget {
  const RagTab({
    super.key,
    required this.guides,
    required this.role,
    required this.currentDestination,
    required this.onAddGuide,
    this.httpClient,
  });

  final List<InsiderGuide> guides;
  final UserRole role;
  final String currentDestination;
  final void Function(InsiderGuide guide) onAddGuide;
  final http.Client? httpClient;

  @override
  State<RagTab> createState() => _RagTabState();
}

class _RagTabState extends State<RagTab> {
  final TextEditingController _analyzerCtrl = TextEditingController();
  final TextEditingController _quoteCtrl = TextEditingController();
  final TextEditingController _ragQueryCtrl = TextEditingController();

  String _query = '';
  String _filterType = 'ALL';
  ScamRagAnalysisResult? _analysis;
  RagGroundedAnswerResult? _groundedAnswer;
  bool _analyzing = false;
  bool _askingRag = false;
  bool _hinglishScript = false;
  int _selectedTariffIndex = 0;
  double _enteredQuote = 0;

  // Lazy voice & TTS helpers (safe in headless tests)
  stt.SpeechToText? _speech;
  bool _isListening = false;
  FlutterTts? _tts;

  String get _currentCity => widget.currentDestination.split(',').first.trim();

  @override
  void dispose() {
    _analyzerCtrl.dispose();
    _quoteCtrl.dispose();
    _ragQueryCtrl.dispose();
    try {
      _speech?.stop();
    } catch (_) {}
    try {
      _tts?.stop();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _runDeepAnalysis([String? overrideText]) async {
    final text = (overrideText ?? _analyzerCtrl.text).trim();
    if (text.isEmpty) return;

    // Immediate local hybrid analysis so UI reacts instantaneously
    final localResult = ScamRagEngine.analyzeLocal(
      text: text,
      destination: widget.currentDestination,
      guides: widget.guides,
    );
    setState(() {
      _analysis = localResult;
      _analyzing = BackendApiService.isConfigured;
    });

    if (BackendApiService.isConfigured && !ScamRagEngine.isCasualNonTravelInput(text)) {
      final remote = await BackendApiService.analyzeScamWithRag(
        text: text,
        destination: widget.currentDestination,
        client: widget.httpClient,
      );
      if (!mounted) return;
      setState(() {
        if (remote != null) _analysis = remote;
        _analyzing = false;
      });
    } else if (_analyzing) {
      setState(() => _analyzing = false);
    }
  }

  Future<void> _askGroundedRag([String? overrideQuery]) async {
    final q = (overrideQuery ?? _ragQueryCtrl.text).trim();
    if (q.isEmpty) {
      setState(() => _groundedAnswer = null);
      return;
    }

    final localAns = ScamRagEngine.askLocal(
      query: q,
      destination: widget.currentDestination,
      guides: widget.guides,
      typeFilter: (_filterType == 'ALL' || _filterType == 'THIS_TRIP') ? null : _filterType,
    );
    setState(() {
      _groundedAnswer = localAns;
      _askingRag = BackendApiService.isConfigured;
    });

    if (BackendApiService.isConfigured) {
      final remote = await BackendApiService.askRagGrounded(
        query: q,
        destination: widget.currentDestination,
        typeFilter: _filterType,
        client: widget.httpClient,
      );
      if (!mounted) return;
      setState(() {
        if (remote != null) _groundedAnswer = remote;
        _askingRag = false;
      });
    }
  }

  Future<void> _toggleVoiceInput() async {
    if (_isListening) {
      try {
        await _speech?.stop();
      } catch (_) {}
      if (mounted) setState(() => _isListening = false);
      return;
    }
    try {
      _speech ??= stt.SpeechToText();
      final available = await _speech!.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
      if (!available) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission unavailable on this device.')),
        );
        return;
      }
      setState(() => _isListening = true);
      await _speech!.listen(
        listenOptions: stt.SpeechListenOptions(listenFor: const Duration(seconds: 15)),
        onResult: (res) {
          if (!mounted) return;
          setState(() {
            _analyzerCtrl.text = res.recognizedWords;
          });
          if (res.finalResult && res.recognizedWords.trim().isNotEmpty) {
            setState(() => _isListening = false);
            _runDeepAnalysis(res.recognizedWords.trim());
          }
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Voice input unavailable — type or paste quote instead.')),
      );
    }
  }

  Future<void> _speakScript(String text) async {
    try {
      _tts ??= FlutterTts();
      await _tts!.setLanguage(_hinglishScript ? 'hi-IN' : 'en-IN');
      await _tts!.setSpeechRate(0.48);
      await _tts!.speak(text);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('TTS unavailable here — script copied to clipboard.')),
      );
      Clipboard.setData(ClipboardData(text: text));
    }
  }

  void _openQrThreatScanner() {
    var handled = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.62,
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Scan UPI / Booking QR for Fraud',
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Text(
              'Inspects UPI VPA handles, hidden amount parameters, and suspicious shortlinks before you pay.',
              style: TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: MobileScanner(
                  onDetect: (capture) {
                    if (handled) return;
                    final raw = capture.barcodes.firstOrNull?.rawValue?.trim();
                    if (raw != null && raw.isNotEmpty) {
                      handled = true;
                      Navigator.pop(ctx);
                      _analyzerCtrl.text = raw;
                      _runDeepAnalysis(raw);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddGuideSheet() {
    final titleCtrl = TextEditingController();
    final destCtrl = TextEditingController(text: _currentCity);
    final summaryCtrl = TextEditingController();
    final adviceCtrl = TextEditingController();
    String type = 'SCAM_ALERT';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          padding: EdgeInsets.only(
            left: 22,
            right: 22,
            top: 22,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          decoration: const BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ingest Verified RAG Alert / Tip',
                style: TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'serif'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: destCtrl,
                      style: const TextStyle(color: AppColors.ink, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'City (e.g. Goa)',
                        filled: true,
                        fillColor: AppColors.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: type,
                    dropdownColor: AppColors.card,
                    items: const [
                      DropdownMenuItem(value: 'SCAM_ALERT', child: Text('Scam Alert', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: 'HIDDEN_GEM', child: Text('Hidden Gem', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: 'PERMIT_RULE', child: Text('Permit Rule', style: TextStyle(fontSize: 12))),
                    ],
                    onChanged: (v) {
                      if (v != null) setModal(() => type = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Title (e.g., Night Taxi Meter Overcharge)',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: summaryCtrl,
                maxLines: 2,
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'What happens / warning details...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: adviceCtrl,
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Safe action advice...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    final summary = summaryCtrl.text.trim();
                    if (title.isEmpty || summary.isEmpty) return;
                    widget.onAddGuide(
                      InsiderGuide(
                        id: 'rag-${DateTime.now().millisecondsSinceEpoch}',
                        destination: destCtrl.text.trim().isEmpty ? 'India' : destCtrl.text.trim(),
                        title: title,
                        type: type,
                        summary: summary,
                        actionAdvice: adviceCtrl.text.trim().isEmpty
                            ? 'Verify official tariff before paying.'
                            : adviceCtrl.text.trim(),
                        sourceRef: 'rag/community_indexed.md · 98% match',
                        tags: title.toLowerCase().split(RegExp(r'\s+')).take(5).toList(),
                      ),
                    );
                    Navigator.pop(ctx);
                  },
                  child: const Text('Embed into RAG Vector KB', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _riskColor(int score) {
    if (score <= 0) return AppColors.muted;
    if (score >= 70) return AppColors.coral;
    if (score >= 45) return AppColors.amber;
    return AppColors.emerald;
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final cityLower = _currentCity.toLowerCase();
    final filtered = widget.guides.where((g) {
      final typeMatch = _filterType == 'ALL'
          ? true
          : _filterType == 'THIS_TRIP'
              ? g.destination.toLowerCase().contains(cityLower) ||
                  cityLower.contains(g.destination.toLowerCase()) ||
                  g.destination.toLowerCase() == 'india'
              : g.type == _filterType;
      final hay = '${g.destination} ${g.title} ${g.summary} ${g.actionAdvice} ${g.tags.join(' ')}'.toLowerCase();
      final queryMatch = q.isEmpty ||
          ScamRagEngine.tokenize(q).any((word) => hay.contains(word)) ||
          hay.contains(q);
      return typeMatch && queryMatch;
    }).toList()
      ..sort((a, b) {
        final scoreA = ScamRagEngine.computeSemanticScore(
          guide: a,
          query: _query,
          destination: widget.currentDestination,
        );
        final scoreB = ScamRagEngine.computeSemanticScore(
          guide: b,
          query: _query,
          destination: widget.currentDestination,
        );
        return scoreB.compareTo(scoreA);
      });

    final tariffs = ScamRagEngine.tariffsForCity(widget.currentDestination);
    final safeTariffIdx = _selectedTariffIndex.clamp(0, tariffs.length - 1);
    final selectedTariff = tariffs[safeTariffIdx];
    final quoteCheck = _enteredQuote > 0
        ? ScamRagEngine.evaluateQuote(benchmark: selectedTariff, quoteInr: _enteredQuote)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. REAL-BASED HYBRID RAG SCAM & UPI THREAT DETECTOR
        CleanCard(
          borderColor: AppColors.coral.withValues(alpha: 0.28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'AI Scam & UPI Shield',
                      style: TextStyle(color: AppColors.ink, fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  SoftPillBadge(
                    label: BackendApiService.isConfigured ? 'PGVector RAG' : 'Hybrid RAG',
                    color: AppColors.coral,
                    icon: Icons.shield_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Analyze driver quotes, rental rules, UPI QR links, or WhatsApp messages against city tariffs & RAG scam intel.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('rag_threat_input'),
                controller: _analyzerCtrl,
                maxLines: 2,
                style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'Paste quote / UPI link / message, or tap Mic / QR...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                  filled: true,
                  fillColor: AppColors.bg,
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Voice Input',
                        icon: Icon(
                          _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                          color: _isListening ? AppColors.coral : AppColors.sageDark,
                          size: 20,
                        ),
                        onPressed: _toggleVoiceInput,
                      ),
                      IconButton(
                        tooltip: 'Scan UPI / Booking QR',
                        icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.sageDark, size: 20),
                        onPressed: _openQrThreatScanner,
                      ),
                    ],
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    (
                      label: 'Rental ID Trap',
                      payload: 'Scooter ₹1500/day + leave original Aadhar card and pay ₹1000 to scootergoa@ybl',
                    ),
                    (
                      label: 'UPI Refund QR',
                      payload: 'Hotel refund ₹2400 approved: enter UPI PIN on collect link bit.ly/refund-upi',
                    ),
                    (
                      label: 'VIP Bypass Tout',
                      payload: 'Official counter closed today, VIP darshan backdoor ₹3000 cash only',
                    ),
                    (
                      label: 'Cab Overcharge',
                      payload: 'Taxi from airport to Calangute ₹2800 fixed rate no meter',
                    ),
                  ].map((sample) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(sample.label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.ink)),
                        backgroundColor: AppColors.sageSoft,
                        visualDensity: VisualDensity.compact,
                        side: BorderSide.none,
                        onPressed: () {
                          _analyzerCtrl.text = sample.payload;
                          _runDeepAnalysis(sample.payload);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('rag_deep_scan_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.coral,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: _analyzing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.radar_rounded, size: 17),
                  label: Text(
                    _analyzing ? 'Querying Vector RAG...' : 'Deep Scan with Scam RAG',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  onPressed: () => _runDeepAnalysis(),
                ),
              ),
              if (_analysis != null) ...[
                const SizedBox(height: 12),
                _buildAnalysisPanel(_analysis!),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. INTERACTIVE FAIR TARIFF & QUOTE OVERCHARGE COMPARATOR + HELPLINES
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '$_currentCity Fair Tariff & Quote Meter',
                      style: const TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SoftPillBadge(label: 'Zero Overpay', color: AppColors.emerald),
                ],
              ),
              const SizedBox(height: 8),
              ...tariffs.asMap().entries.map((entry) {
                final idx = entry.key;
                final t = entry.value;
                final active = idx == safeTariffIdx;
                return InkWell(
                  onTap: () => setState(() => _selectedTariffIndex = idx),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: active ? AppColors.sageSoft : AppColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: active ? AppColors.sage : AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.item, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                              Text(t.authority, style: const TextStyle(color: AppColors.muted, fontSize: 10)),
                            ],
                          ),
                        ),
                        Text(
                          t.fairRate,
                          style: const TextStyle(color: AppColors.sageDark, fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('rag_quote_compare_input'),
                      controller: _quoteCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                      onChanged: (v) {
                        setState(() {
                          _enteredQuote = double.tryParse(v.trim()) ?? 0;
                        });
                      },
                      decoration: InputDecoration(
                        isDense: true,
                        prefixText: '₹ ',
                        hintText: 'Vendor quote for ${selectedTariff.item}',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w500),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ),
                  if (quoteCheck != null) ...[
                    const SizedBox(width: 8),
                    SoftPillBadge(
                      label: quoteCheck.statusLabel,
                      color: quoteCheck.isOvercharge ? AppColors.coral : AppColors.emerald,
                    ),
                  ],
                ],
              ),
              if (quoteCheck != null) ...[
                const SizedBox(height: 5),
                Text(
                  quoteCheck.detail,
                  style: TextStyle(
                    color: quoteCheck.isOvercharge ? AppColors.coral : AppColors.emerald,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const Divider(height: 18, color: AppColors.border),
              const Text(
                '1-Tap Emergency & Cyber Fraud Helplines',
                style: TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _HelplinePill(
                    label: '112 SOS',
                    color: AppColors.coral,
                    onTap: () => N8nWebhookService.dialNumber('112'),
                  ),
                  const SizedBox(width: 6),
                  _HelplinePill(
                    label: '1363 Tourist',
                    color: AppColors.sage,
                    onTap: () => N8nWebhookService.dialNumber('1363'),
                  ),
                  const SizedBox(width: 6),
                  _HelplinePill(
                    label: '1930 Cyber/UPI',
                    color: AppColors.amber,
                    onTap: () => N8nWebhookService.dialNumber('1930'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. SEMANTIC VECTOR RAG Q&A + VERIFIED KB
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Grounded RAG Knowledge Base',
                      style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ),
                  InkWell(
                    onTap: _openAddGuideSheet,
                    borderRadius: BorderRadius.circular(999),
                    child: const SoftPillBadge(label: '+ Add Tip', color: AppColors.sage),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Ask permit, scam, or local rate questions with cited RAG evidence.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('rag_kb_search_input'),
                      controller: _ragQueryCtrl,
                      style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
                      onChanged: (v) => setState(() => _query = v),
                      onSubmitted: (v) => _askGroundedRag(v),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage, size: 19),
                        hintText: 'Ask "aadhar legal?", "mahakal pass", "boat rate"...',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('rag_ask_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sageDark,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => _askGroundedRag(),
                    child: _askingRag
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Ask RAG', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              if (_groundedAnswer != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.sage.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _groundedAnswer!.sourceLabel,
                            style: const TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                          SoftPillBadge(
                            label: '${_groundedAnswer!.confidence}% confidence',
                            color: AppColors.emerald,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _groundedAnswer!.answer,
                        style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ('ALL', 'All'),
                  ('THIS_TRIP', _currentCity),
                  ('SCAM_ALERT', 'Scam Alerts'),
                  ('HIDDEN_GEM', 'Hidden Gems'),
                  ('PERMIT_RULE', 'Permits'),
                ].map((pair) {
                  final active = _filterType == pair.$1;
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: active,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.sageSoft,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : AppColors.ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _filterType = pair.$1),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          CleanCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No local guides matched "$_query" for $_currentCity',
                  style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tip: Verify meter fares, ask for official GST receipts, and add a local tip below for your squad.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text('Add Tip for $_currentCity'),
                  onPressed: _openAddGuideSheet,
                ),
              ],
            ),
          )
        else
          ...filtered.map((guide) {
            final color = guide.type == 'SCAM_ALERT'
                ? AppColors.coral
                : guide.type == 'PERMIT_RULE'
                    ? AppColors.amber
                    : AppColors.sage;
            final matchPct = ScamRagEngine.computeSemanticScore(
              guide: guide,
              query: _query,
              destination: widget.currentDestination,
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CleanCard(
                borderColor: color.withValues(alpha: 0.25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SoftPillBadge(label: guide.type.replaceAll('_', ' '), color: color),
                        Row(
                          children: [
                            SoftPillBadge(label: '$matchPct% match', color: AppColors.emerald),
                            const SizedBox(width: 6),
                            Text(guide.destination, style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(guide.title, style: const TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(guide.summary, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.sageSoft, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.verified_user_outlined, size: 15, color: color),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(guide.actionAdvice, style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(guide.sourceRef, style: const TextStyle(color: AppColors.muted, fontFamily: 'monospace', fontSize: 10)),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAnalysisPanel(ScamRagAnalysisResult result) {
    final color = _riskColor(result.riskScore);
    final activeScript = _hinglishScript ? result.counterScriptHi : result.counterScriptEn;
    final ent = result.entities;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  result.verdict,
                  style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                'Risk ${result.riskScore}%',
                style: const TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            result.engineLabel,
            style: const TextStyle(color: AppColors.muted, fontSize: 10, fontFamily: 'monospace'),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: result.riskScore / 100.0,
              minHeight: 7,
              backgroundColor: AppColors.border,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),

          // Extracted Entities
          if (ent.quotedAmount != null || ent.upiVpa != null || ent.overchargePercent != null || ent.urls.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (ent.quotedAmount != null)
                  SoftPillBadge(
                    label: 'Quoted ₹${ent.quotedAmount!.toStringAsFixed(0)}',
                    color: AppColors.ink,
                  ),
                if (ent.fairRange != null)
                  SoftPillBadge(
                    label: 'Fair ${ent.fairRange}',
                    color: AppColors.emerald,
                  ),
                if (ent.overchargePercent != null && ent.overchargePercent! > 0)
                  SoftPillBadge(
                    label: '+${ent.overchargePercent}% Overcharge',
                    color: AppColors.coral,
                  ),
                if (ent.upiVpa != null)
                  SoftPillBadge(
                    label: 'UPI: ${ent.upiVpa}',
                    color: AppColors.amber,
                  ),
                if (ent.urls.isNotEmpty)
                  SoftPillBadge(
                    label: 'URL: ${ent.urls.first}',
                    color: AppColors.coral,
                  ),
              ],
            ),
          ],

          // 4-Axis Risk Breakdown
          const SizedBox(height: 10),
          Row(
            children: [
              _AxisMeter(label: 'Pay/UPI', value: result.breakdown.payment),
              const SizedBox(width: 6),
              _AxisMeter(label: 'Pricing', value: result.breakdown.pricing),
              const SizedBox(width: 6),
              _AxisMeter(label: 'ID Risk', value: result.breakdown.identity),
              const SizedBox(width: 6),
              _AxisMeter(label: 'Tout/Link', value: result.breakdown.touting),
            ],
          ),

          const SizedBox(height: 10),
          ...result.redFlags.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $f', style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.35)),
            ),
          ),

          if (result.safetyActions.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'Recommended Defense:',
              style: TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            ...result.safetyActions.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('✓ $a', style: const TextStyle(color: AppColors.ink, fontSize: 11, height: 1.3)),
              ),
            ),
          ],

          // Cited RAG Evidence
          if (result.citations.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Cited RAG Intelligence:',
              style: TextStyle(color: AppColors.muted, fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: result.citations.asMap().entries.map((entry) {
                final idx = entry.key + 1;
                final cit = entry.value;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    '[$idx] ${cit.guide.title} · ${cit.matchPercent}%',
                    style: const TextStyle(color: AppColors.ink, fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                );
              }).toList(),
            ),
          ],

          // Bilingual Counter-Script + TTS + Copy + 1930 Report
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Counter-Script:',
                style: TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w800),
              ),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('EN', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                    selected: !_hinglishScript,
                    visualDensity: VisualDensity.compact,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.card,
                    labelStyle: TextStyle(color: !_hinglishScript ? Colors.white : AppColors.ink),
                    onSelected: (_) => setState(() => _hinglishScript = false),
                  ),
                  const SizedBox(width: 4),
                  ChoiceChip(
                    label: const Text('Hinglish', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                    selected: _hinglishScript,
                    visualDensity: VisualDensity.compact,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.card,
                    labelStyle: TextStyle(color: _hinglishScript ? Colors.white : AppColors.ink),
                    onSelected: (_) => setState(() => _hinglishScript = true),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.sageSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activeScript,
                  style: const TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w600, height: 1.35),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 13, color: AppColors.sageDark),
                      label: const Text('Copy', style: TextStyle(fontSize: 11, color: AppColors.sageDark, fontWeight: FontWeight.w700)),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: activeScript));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Counter-script copied!')),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.volume_up_rounded, size: 14, color: AppColors.sageDark),
                      label: const Text('Speak', style: TextStyle(fontSize: 11, color: AppColors.sageDark, fontWeight: FontWeight.w700)),
                      onPressed: () => _speakScript(activeScript),
                    ),
                    const Spacer(),
                    if (result.riskScore >= 60)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.report_gmailerrorred_rounded, size: 14, color: AppColors.coral),
                        label: const Text('1930 Brief', style: TextStyle(fontSize: 11, color: AppColors.coral, fontWeight: FontWeight.w800)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: result.cyberReportTemplate));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('1930 Cyber Fraud Brief copied! Ready to paste or call 1930.')),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AxisMeter extends StatelessWidget {
  const _AxisMeter({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = value >= 70 ? AppColors.coral : (value >= 40 ? AppColors.amber : AppColors.emerald);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 9.5, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '$value%',
                  style: TextStyle(color: c, fontSize: 9.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: value / 100.0,
                minHeight: 4,
                backgroundColor: AppColors.border,
                valueColor: AlwaysStoppedAnimation<Color>(c),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HelplinePill extends StatelessWidget {
  const _HelplinePill({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.call_outlined, size: 12, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
