import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/services/voice_call_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class AiVoiceCallDialog extends StatefulWidget {
  const AiVoiceCallDialog({
    super.key,
    required this.initialSession,
    this.localContext,
    this.httpClient,
    this.autoAccept = false,
    this.onActionExecuted,
  });

  final VoiceCallSession initialSession;
  final AppAiContext? localContext;
  final http.Client? httpClient;
  final bool autoAccept;
  final void Function(String actionTaken)? onActionExecuted;

  @override
  State<AiVoiceCallDialog> createState() => _AiVoiceCallDialogState();
}

class _AiVoiceCallDialogState extends State<AiVoiceCallDialog>
    with SingleTickerProviderStateMixin {
  late VoiceCallSession _session;
  late final AnimationController _pulseCtrl;
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  final TextEditingController _manualCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  bool _accepted = false;
  bool _isSpeaking = false;
  bool _isListening = false;
  bool _isThinking = false;
  bool _sttAvailable = false;
  bool _muted = false;
  bool _speakerOn = true;
  String _livePartialSpeech = '';
  int _elapsedSeconds = 0;
  Timer? _callTimer;
  Timer? _silenceDebounce;
  String? _notifiedAction;

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession;
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    unawaited(_initVoiceEngines());
    if (widget.autoAccept) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_acceptCall());
      });
    }
  }

  Future<void> _initVoiceEngines() async {
    try {
      await _tts.setLanguage('en-IN');
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.02);
      await _tts.awaitSpeakCompletion(true);
      _tts.setCompletionHandler(() {
        if (!mounted) return;
        setState(() => _isSpeaking = false);
      });
    } catch (_) {
      // Safe on headless/test environments without native TTS.
    }

    try {
      final ok = await _stt.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (!mounted) return;
          setState(() => _isListening = false);
        },
      );
      if (mounted) {
        setState(() => _sttAvailable = ok);
      }
    } catch (_) {
      if (mounted) setState(() => _sttAvailable = false);
    }
  }

  @override
  void dispose() {
    _callTimer?.cancel();
    _silenceDebounce?.cancel();
    _pulseCtrl.dispose();
    _manualCtrl.dispose();
    _scrollCtrl.dispose();
    try {
      _tts.stop();
      _stt.stop();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _acceptCall() async {
    if (_accepted) return;
    setState(() => _accepted = true);
    final updated = await VoiceCallService.acceptCall(
      _session,
      client: widget.httpClient,
    );
    if (!mounted) return;
    if (updated != null) {
      setState(() => _session = updated);
    }

    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds += 1);
    });

    final openingLine = _session.transcript.isNotEmpty
        ? _session.transcript.first.text
        : 'Namaste ${_session.userName}, Travora AI bol raha hoon.';
    await _speakAndThenListen(openingLine);
  }

  Future<void> _declineCall() async {
    await VoiceCallService.declineCall(_session, client: widget.httpClient);
    if (mounted) Navigator.of(context).pop(_session);
  }

  Future<void> _hangupCall() async {
    _callTimer?.cancel();
    _silenceDebounce?.cancel();
    try {
      await _tts.stop();
      await _stt.stop();
    } catch (_) {}
    await VoiceCallService.hangupCall(_session, client: widget.httpClient);
    if (mounted) Navigator.of(context).pop(_session);
  }

  Future<void> _speakAndThenListen(String text) async {
    if (!mounted) return;
    _scrollToBottom();
    if (_speakerOn) {
      setState(() => _isSpeaking = true);
      try {
        await _tts.speak(text);
      } catch (_) {
        // Ignore if TTS unavailable
      }
      if (!mounted) return;
      setState(() => _isSpeaking = false);
    }
    if (!_muted && _sttAvailable && _session.status != 'COMPLETED') {
      await _startListening();
    }
  }

  Future<void> _startListening() async {
    if (!_sttAvailable || _isThinking || _isSpeaking || _muted) return;
    try {
      setState(() {
        _isListening = true;
        _livePartialSpeech = '';
      });
      await _stt.listen(
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          partialResults: true,
        ),
        onResult: (res) {
          if (!mounted) return;
          setState(() => _livePartialSpeech = res.recognizedWords);
          if (res.finalResult && res.recognizedWords.trim().isNotEmpty) {
            final spoken = res.recognizedWords.trim();
            _livePartialSpeech = '';
            unawaited(_submitUserTurn(spoken));
          }
        },
      );
    } catch (_) {
      if (mounted) setState(() => _isListening = false);
    }
  }

  Future<void> _stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
    if (mounted) setState(() => _isListening = false);
  }

  Future<void> _submitUserTurn(String message) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty || _isThinking) return;
    await _stopListening();
    try {
      await _tts.stop();
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _isThinking = true;
      _livePartialSpeech = '';
    });

    final resp = await VoiceCallService.sendTurn(
      session: _session,
      userMessage: trimmed,
      localContext: widget.localContext,
      client: widget.httpClient,
    );

    if (!mounted) return;
    setState(() {
      _session = resp.session;
      _isThinking = false;
    });

    if (resp.actionTaken != null &&
        resp.actionTaken!.isNotEmpty &&
        resp.actionTaken != _notifiedAction) {
      _notifiedAction = resp.actionTaken;
      widget.onActionExecuted?.call(resp.actionTaken!);
    }

    await _speakAndThenListen(resp.reply);

    if (resp.shouldHangup && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.of(context).pop(_session);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  String _formatDuration(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  List<String> _quickReplySuggestions() {
    switch (_session.callPurpose) {
      case 'WELCOME_ONBOARDING':
        return [
          'Trip kaise plan karun?',
          'UPI split kaise kaam karta hai?',
          'Weather shield kya hai?',
          'Thanks bye',
        ];
      case 'WEATHER_ALERT':
        return ['Haan swap kardo', 'Kaunsa indoor spot hai?', 'Abhi rehne do, bye'];
      case 'SAFE_CHECKIN':
        return ['Haan main bilkul safe hoon', 'Help chahiye SOS'];
      case 'SETTLEMENT_REMINDER':
        return ['Haan UPI summary bhejo', 'Thanks bye'];
      default:
        return [
          'Thailand trip plan batao',
          'Mera trip status batao',
          'Weather in Delhi',
          'Thanks bye',
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: const Color(0xFF0E1713),
      child: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF10221A),
                Color(0xFF0C1511),
                Color(0xFF080D0B),
              ],
            ),
          ),
          child: _accepted ? _buildActiveCallView() : _buildIncomingRingView(),
        ),
      ),
    );
  }

  Widget _buildIncomingRingView() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _session.isInternetCall ? Icons.wifi_calling_3_rounded : Icons.call,
                  color: const Color(0xFF7CE8A5),
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  _session.isInternetCall
                      ? 'IN-APP INTERNET CALL (₹0 FREE)'
                      : 'SIM NETWORK CALL',
                  style: const TextStyle(
                    color: Color(0xFF7CE8A5),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          if (_session.fallbackTriggered) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.amber.withValues(alpha: 0.35)),
              ),
              child: Text(
                _session.readableFallbackReason,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFFD88A),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const Spacer(),
          AnimatedBuilder(
            animation: _pulseCtrl,
            builder: (context, child) {
              final scale = 1.0 + (_pulseCtrl.value * 0.16);
              return Stack(
                alignment: Alignment.center,
                children: [
                  Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 152,
                      height: 152,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF4B6F50).withValues(alpha: 0.24),
                      ),
                    ),
                  ),
                  Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF4B6F50), Color(0xFF2D8A56)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF4B6F50).withValues(alpha: 0.45),
                          blurRadius: 28,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 46,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 26),
          const Text(
            'Travora AI Calling...',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _session.purposeLabel,
            style: const TextStyle(
              color: Color(0xFF9EE8BC),
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _session.phoneNumber.isNotEmpty
                ? 'For ${_session.userName} (${_session.phoneNumber})'
                : 'For ${_session.userName}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 13,
            ),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _CircleCallAction(
                icon: Icons.call_end_rounded,
                label: 'Decline',
                color: AppColors.coral,
                onTap: _declineCall,
              ),
              _CircleCallAction(
                icon: Icons.call_rounded,
                label: 'Answer AI',
                color: const Color(0xFF27AE60),
                onTap: _acceptCall,
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _buildActiveCallView() {
    final statusText = _isThinking
        ? 'AI thinking...'
        : _isSpeaking
            ? 'Travora AI speaking...'
            : _isListening
                ? 'Listening to your voice...'
                : 'Connected • Tap Mic or type';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF27AE60).withValues(alpha: 0.2),
                ),
                child: const Icon(Icons.wifi_calling_3_rounded, color: Color(0xFF7CE8A5), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Travora AI • ${_session.purposeLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_formatDuration(_elapsedSeconds)}  •  $statusText',
                      style: const TextStyle(color: Color(0xFF9EE8BC), fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              if (_session.actionTaken != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF27AE60).withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFF7CE8A5).withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    _session.actionTaken!,
                    style: const TextStyle(color: Color(0xFF7CE8A5), fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
        if (_session.fallbackTriggered)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _session.readableFallbackReason,
                style: const TextStyle(color: Color(0xFFFFD88A), fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: _session.transcript.length + (_livePartialSpeech.isNotEmpty ? 1 : 0),
            itemBuilder: (context, idx) {
              if (idx >= _session.transcript.length) {
                return Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10, left: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF27AE60).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF7CE8A5).withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      '$_livePartialSpeech...',
                      style: const TextStyle(color: Colors.white70, fontSize: 13, fontStyle: FontStyle.italic),
                    ),
                  ),
                );
              }

              final item = _session.transcript[idx];
              return Align(
                alignment: item.isAi ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: EdgeInsets.only(
                    bottom: 10,
                    left: item.isAi ? 0 : 48,
                    right: item.isAi ? 48 : 0,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: item.isAi
                        ? Colors.white.withValues(alpha: 0.09)
                        : const Color(0xFF2E6F40),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: item.isAi ? 0.12 : 0.05),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.isAi ? 'Travora AI' : _session.userName,
                        style: TextStyle(
                          color: item.isAi ? const Color(0xFF7CE8A5) : Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.text,
                        style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: _quickReplySuggestions().map((chip) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _isThinking ? null : () => unawaited(_submitUserTurn(chip)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF172C20),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        chip,
                        style: TextStyle(
                          color: _isThinking
                              ? Colors.white.withValues(alpha: 0.5)
                              : Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manualCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Bolne ke bajaye type bhi kar sakte ho...',
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 12),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (val) {
                    _manualCtrl.clear();
                    unawaited(_submitUserTurn(val));
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: const Color(0xFF2E6F40)),
                onPressed: _isThinking
                    ? null
                    : () {
                        final text = _manualCtrl.text;
                        _manualCtrl.clear();
                        unawaited(_submitUserTurn(text));
                      },
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _SmallCallControl(
                icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                label: _muted ? 'Unmute' : (_isListening ? 'Listening' : 'Speak'),
                active: _isListening || !_muted,
                onTap: () {
                  if (_isListening) {
                    unawaited(_stopListening());
                  } else {
                    setState(() => _muted = false);
                    unawaited(_startListening());
                  }
                },
              ),
              _CircleCallAction(
                icon: Icons.call_end_rounded,
                label: 'End Call',
                color: AppColors.coral,
                onTap: _hangupCall,
              ),
              _SmallCallControl(
                icon: _speakerOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                label: _speakerOn ? 'Speaker' : 'Silent',
                active: _speakerOn,
                onTap: () {
                  setState(() => _speakerOn = !_speakerOn);
                  if (!_speakerOn) {
                    try {
                      _tts.stop();
                    } catch (_) {}
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CircleCallAction extends StatelessWidget {
  const _CircleCallAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 28),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallCallControl extends StatelessWidget {
  const _SmallCallControl({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.06),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 11),
        ),
      ],
    );
  }
}
