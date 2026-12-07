import 'dart:convert';
import 'package:http/http.dart' as http;

class N8nDispatchResult {
  const N8nDispatchResult({
    required this.success,
    required this.statusCode,
    required this.message,
    required this.rawBody,
    this.whatsappSent = false,
    this.whatsappPreview,
  });

  final bool success;
  final int statusCode;
  final String message;
  final String rawBody;
  final bool whatsappSent;
  final String? whatsappPreview;
}

class N8nWebhookService {
  static const String defaultProductionUrl =
      'https://utkarsh006.app.n8n.cloud/webhook/tripcraft-event';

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
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      final ok = response.statusCode >= 200 && response.statusCode < 300;
      bool waSent = false;
      String? waPreview;
      if (response.body.isNotEmpty) {
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            waSent = decoded['whatsapp_sent'] == true;
            waPreview = (decoded['whatsapp_preview'] ??
                    decoded['fallback_reply_preview'] ??
                    decoded['message'])
                ?.toString();
          }
        } catch (_) {
          // Keep rawBody fallback when response is non-JSON.
        }
      }

      return N8nDispatchResult(
        success: ok,
        statusCode: response.statusCode,
        message: ok
            ? (waSent
                ? 'n8n executed & WhatsApp sent (HTTP ${response.statusCode})'
                : 'n8n workflow executed (HTTP ${response.statusCode})')
            : 'n8n returned HTTP ${response.statusCode} (check workflow Publish status)',
        rawBody: response.body.isEmpty ? '{}' : response.body,
        whatsappSent: waSent,
        whatsappPreview: waPreview,
      );
    } catch (e) {
      return N8nDispatchResult(
        success: false,
        statusCode: 0,
        message: 'Local simulation fallback (network/n8n unreachable: $e)',
        rawBody: jsonEncode({'mode': 'offline-fallback', 'payload': payload}),
      );
    } finally {
      if (shouldClose) activeClient.close();
    }
  }
}
