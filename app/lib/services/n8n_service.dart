import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

class N8nDispatchResult {
  const N8nDispatchResult({
    required this.success,
    required this.statusCode,
    required this.message,
    required this.rawBody,
    this.whatsappSent = false,
    this.whatsappPreview,
    this.whatsappWaMeUrl,
    this.whatsappErrorReason,
  });

  final bool success;
  final int statusCode;
  final String message;
  final String rawBody;
  final bool whatsappSent;
  final String? whatsappPreview;
  final String? whatsappWaMeUrl;
  final String? whatsappErrorReason;
}

class BackendHealthResult {
  const BackendHealthResult({
    required this.reachable,
    required this.statusCode,
    required this.message,
    this.databaseMode,
    this.ragGuidesCount,
    this.mcpTools = const [],
  });

  final bool reachable;
  final int statusCode;
  final String message;
  final String? databaseMode;
  final int? ragGuidesCount;
  final List<String> mcpTools;
}

class N8nWebhookService {
  static const String defaultProductionUrl =
      'https://utkarsh006.app.n8n.cloud/webhook/tripcraft-event';

  static String _cleanBrokenEncoding(String text) {
    // Clean mangled emoji placeholders sometimes returned by external webhooks.
    return text.replaceAll('\uFFFD', '').trim();
  }

  static String buildLocalSmartReply(Map<String, dynamic> payload) {
    final eventType = (payload['event_type'] ?? 'USER_QUERY').toString().toUpperCase();
    final destination = (payload['destination'] ?? 'Goa, India').toString();
    final city = destination.split(',').first.trim();
    final query = (payload['query'] ?? payload['error_message'] ?? '').toString().trim();

    if (eventType == 'SETTLEMENT_SUMMARY') {
      final rawTransfers = payload['transfers'];
      if (rawTransfers is List && rawTransfers.isNotEmpty) {
        final lines = rawTransfers.map((t) {
          if (t is Map) {
            return '• ${t['from']} → ${t['to']}: ₹${t['amount']}';
          }
          return '• $t';
        }).join('\n');
        return '💸 *Travora AI · Settlement ($destination)*\n$lines\n\nPay via 1-Tap UPI in the Split tab.';
      }
      return '✅ *Travora AI · Settlement ($destination)*\nAll group balances are settled!';
    }

    if (eventType == 'SAFE_CHECKIN_SOS') {
      final who = (payload['triggered_by'] ?? 'Traveler').toString();
      return '🚨 *Travora AI · Safe Check-In SOS*\n📍 $destination\n👤 Triggered by: $who\n\nPlease confirm check-in with your squad immediately. Emergency: 112 | Tourist Helpline: 1363';
    }

    if (eventType == 'REPORT_ERROR') {
      final lower = query.toLowerCase();
      if (lower.contains('upi') || lower.contains('pay') || lower.contains('split')) {
        return '🛠️ *Travora Troubleshooter · UPI/Split*\n1. Verify receiver UPI ID (e.g. name@okaxis / @ybl).\n2. Ensure amount is ₹1 – ₹1,00,000.\n3. Use the live QR code in UPI Pay or tap "Mark as Settled".';
      }
      return '🛠️ *Travora Troubleshooter*\nIssue logged: "$query"\n1. Verify n8n workflow is Published (/webhook/tripcraft-event).\n2. Offline AI & local RAG remain 100% active.';
    }

    final q = query.toLowerCase();
    if (q.contains('scam') || q.contains('fraud') || q.contains('safe')) {
      return '🛡️ *Travora Scam-Shield · $city*\n• Never leave original Aadhaar/Passport as scooter/bike deposit — give masked photocopy + 360° scratch video.\n• Verify official prepaid taxi/union tariff before boarding.\n• Emergency: 112 | Tourist Helpline: 1363 | Cyber Fraud: 1930.';
    }
    if (q.contains('weather') || q.contains('rain') || q.contains('storm')) {
      return '🌤️ *Weather & Backup Plan · $city*\nIf rain spikes >60%, activate Storm Shield in Itinerary tab to auto-swap outdoor spots with curated indoor cafes, museums & heritage hubs.';
    }
    if (q.contains('hotel') || q.contains('stay') || q.contains('near')) {
      return '🏨 *Stay Advisory · $city*\nBook stays within 2–4 km of central transit hubs, verify GST invoice + cancellation terms, and avoid advance UPI QR links outside verified booking platforms.';
    }
    return '✨ *Travora AI Brief · $destination*\n• Query: ${query.isEmpty ? 'Trip Overview' : query}\n• Tip: Check Scam RAG for fair local fares & Split & UPI for 1-tap group settlements.';
  }

  static Future<N8nDispatchResult> sendTripEvent({
    required String webhookUrl,
    required Map<String, dynamic> payload,
    http.Client? client,
  }) async {
    final activeClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final uri = Uri.parse(webhookUrl.trim());
      final response = await activeClient
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 16));

      final rawText = response.bodyBytes.isEmpty
          ? '{}'
          : utf8.decode(response.bodyBytes, allowMalformed: true);
      final ok = response.statusCode >= 200 && response.statusCode < 300;
      bool waSent = false;
      String? waPreview;
      String? waMeUrl;
      String? waErrorReason;

      if (rawText.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawText);
          if (decoded is Map<String, dynamic>) {
            waSent = decoded['whatsapp_sent'] == true;
            final previewCandidate = decoded['whatsapp_preview'] ??
                decoded['fallback_reply_preview'] ??
                decoded['message'];
            if (previewCandidate != null) {
              waPreview = _cleanBrokenEncoding(previewCandidate.toString());
            }
            waMeUrl = decoded['whatsapp_wa_me']?.toString();
            final errObj = decoded['whatsapp_error'];
            if (errObj is Map) {
              final code = errObj['code']?.toString() ?? '';
              final host = errObj['hostname']?.toString() ?? '';
              if (code.isNotEmpty) {
                waErrorReason = host.isNotEmpty
                    ? 'WhatsApp gateway unreachable ($code: $host)'
                    : 'WhatsApp gateway error ($code)';
              }
            } else if (decoded['troubleshooting_hint'] != null && !waSent) {
              waErrorReason = decoded['troubleshooting_hint'].toString();
            }
          }
        } catch (_) {
          // Keep rawBody fallback when response is non-JSON.
        }
      }

      if (waPreview == null || waPreview.isEmpty || waPreview.startsWith('???')) {
        waPreview = buildLocalSmartReply(payload);
      }

      final statusMessage = ok
          ? (waSent
              ? 'n8n executed & WhatsApp sent (HTTP ${response.statusCode})'
              : (waErrorReason != null
                  ? 'n8n Cloud OK (HTTP ${response.statusCode}) · Direct WhatsApp fallback ready'
                  : 'n8n Cloud answered (HTTP ${response.statusCode})'))
          : 'n8n returned HTTP ${response.statusCode} (local smart fallback active)';

      return N8nDispatchResult(
        success: ok,
        statusCode: response.statusCode,
        message: statusMessage,
        rawBody: rawText,
        whatsappSent: waSent,
        whatsappPreview: waPreview,
        whatsappWaMeUrl: waMeUrl,
        whatsappErrorReason: waErrorReason,
      );
    } catch (e) {
      final localPreview = buildLocalSmartReply(payload);
      return N8nDispatchResult(
        success: false,
        statusCode: 0,
        message: 'Offline AI Fallback active (n8n unreachable)',
        rawBody: jsonEncode({'mode': 'offline-fallback', 'error': e.toString(), 'payload': payload}),
        whatsappPreview: localPreview,
        whatsappErrorReason: e.toString(),
      );
    } finally {
      if (shouldClose) activeClient.close();
    }
  }

  static Future<BackendHealthResult> pingBackendHealth(
    String backendBaseUrl, {
    http.Client? client,
  }) async {
    final trimmed = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      return const BackendHealthResult(
        reachable: false,
        statusCode: 0,
        message: 'Enter your Railway or local backend URL first.',
      );
    }
    final activeClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final uri = Uri.parse('$trimmed/health');
      final res = await activeClient.get(uri).timeout(const Duration(seconds: 10));
      final body = utf8.decode(res.bodyBytes, allowMalformed: true);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          return BackendHealthResult(
            reachable: true,
            statusCode: res.statusCode,
            message: 'Backend online (${decoded['database'] ?? 'connected'})',
            databaseMode: decoded['database']?.toString(),
            ragGuidesCount: (decoded['rag_guides'] as num?)?.toInt(),
            mcpTools: (decoded['mcp_tools'] as List?)?.map((e) => e.toString()).toList() ?? const [],
          );
        }
      }
      return BackendHealthResult(
        reachable: false,
        statusCode: res.statusCode,
        message: 'Backend returned HTTP ${res.statusCode}',
      );
    } catch (e) {
      return BackendHealthResult(
        reachable: false,
        statusCode: 0,
        message: 'Backend unreachable: $e',
      );
    } finally {
      if (shouldClose) activeClient.close();
    }
  }

  static Future<void> openWhatsAppFallback({
    required String phone,
    required String text,
    String? customWaMeUrl,
  }) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final targetUrl = (customWaMeUrl != null && customWaMeUrl.startsWith('http'))
        ? customWaMeUrl
        : (cleanPhone.isNotEmpty
            ? 'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(text)}'
            : 'https://wa.me/?text=${Uri.encodeComponent(text)}');
    final uri = Uri.parse(targetUrl);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  }

  static Future<bool> launchUpiPayment(String upiDeepLink) async {
    try {
      final uri = Uri.parse(upiDeepLink);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> dialNumber(String phoneNumber) async {
    try {
      final uri = Uri(scheme: 'tel', path: phoneNumber.trim());
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
