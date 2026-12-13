import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/ticket_parser_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

Future<TripBooking?> showTicketScannerSheet({
  required BuildContext context,
  required String defaultCity,
  BookingType initialType = BookingType.train,
}) {
  return showModalBottomSheet<TripBooking>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TicketScannerSheetContent(
      defaultCity: defaultCity,
      initialType: initialType,
    ),
  );
}

class _TicketScannerSheetContent extends StatefulWidget {
  const _TicketScannerSheetContent({
    required this.defaultCity,
    required this.initialType,
  });

  final String defaultCity;
  final BookingType initialType;

  @override
  State<_TicketScannerSheetContent> createState() => _TicketScannerSheetContentState();
}

class _TicketScannerSheetContentState extends State<_TicketScannerSheetContent> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    autoZoom: true,
  );
  final TextEditingController _pasteCtrl = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  bool _showPasteMode = false;
  bool _analyzingImage = false;
  bool _handledScan = false;
  String? _statusError;
  late BookingType _selectedType;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
  }

  @override
  void dispose() {
    _scannerController.dispose();
    _pasteCtrl.dispose();
    super.dispose();
  }

  String? _extractBestPayload(BarcodeCapture? capture) {
    if (capture == null || capture.barcodes.isEmpty) return null;
    final candidates = <String>[];
    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        candidates.add(raw);
        continue;
      }
      final disp = b.displayValue?.trim();
      if (disp != null && disp.isNotEmpty) {
        candidates.add(disp);
        continue;
      }
      final rawObj = b.rawDecodedBytes;
      final bytes = switch (rawObj) {
        DecodedBarcodeBytes(:final bytes) => bytes,
        DecodedVisionBarcodeBytes(:final bytes, :final rawBytes) => bytes ?? rawBytes,
        null => null,
      };
      if (bytes != null && bytes.isNotEmpty) {
        final decoded = utf8.decode(bytes, allowMalformed: true).trim();
        if (decoded.isNotEmpty) {
          candidates.add(decoded);
        }
      }
    }
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.length.compareTo(a.length));
    return candidates.first;
  }

  void _handleDecodedPayload(String rawValue) {
    if (_handledScan) return;
    final cleaned = rawValue.trim();
    if (cleaned.isEmpty) {
      setState(() {
        _statusError = 'Empty QR code detected. Please try again or paste SMS text.';
      });
      return;
    }

    final parsed = TicketParserService.parseRawTicketPayload(
      cleaned,
      hintType: _selectedType,
      defaultCity: widget.defaultCity,
    );
    if (parsed == null) {
      setState(() {
        _statusError = 'Could not read ticket fields. Try Paste SMS / QR text.';
      });
      return;
    }
    _handledScan = true;
    Navigator.pop(context, parsed);
  }

  Future<void> _pickAndAnalyzeGalleryImage() async {
    setState(() {
      _analyzingImage = true;
      _statusError = null;
    });
    try {
      final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (picked == null) {
        if (mounted) setState(() => _analyzingImage = false);
        return;
      }
      final capture = await _scannerController.analyzeImage(picked.path);
      final raw = _extractBestPayload(capture);
      if (raw != null && raw.isNotEmpty) {
        if (mounted) _handleDecodedPayload(raw);
      } else if (mounted) {
        setState(() {
          _statusError =
              'QR clear nahi dikh raha image me — QR ko thoda crop/zoom karke screenshot lo, ya Paste SMS / QR use karo.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusError = 'Gallery scan failed on this image. Crop closer to the QR or use Paste SMS / QR.';
        });
      }
    } finally {
      if (mounted) setState(() => _analyzingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scan Ticket QR / Barcode',
                        style: TextStyle(color: AppColors.ink, fontSize: 18.5, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                      ),
                      Text(
                        'Flight BCBP, IRCTC Train QR, Bus Pass or any Ticket QR',
                        style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ModeTab(
                    label: 'Camera / Gallery',
                    icon: Icons.qr_code_scanner_rounded,
                    active: !_showPasteMode,
                    onTap: () => setState(() => _showPasteMode = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ModeTab(
                    label: 'Paste SMS / QR',
                    icon: Icons.sms_outlined,
                    active: _showPasteMode,
                    onTap: () => setState(() => _showPasteMode = true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [BookingType.train, BookingType.flight, BookingType.bus].map((t) {
                final active = _selectedType == t;
                return ChoiceChip(
                  label: Text(t.label),
                  selected: active,
                  selectedColor: AppColors.sage,
                  backgroundColor: AppColors.bg,
                  labelStyle: TextStyle(
                    color: active ? Colors.white : AppColors.ink,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  side: BorderSide(color: active ? AppColors.sage : AppColors.border),
                  onSelected: (_) => setState(() => _selectedType = t),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            if (!_showPasteMode) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: 240,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _scannerController,
                        onDetect: (capture) {
                          final raw = _extractBestPayload(capture);
                          if (raw != null && raw.isNotEmpty) {
                            _handleDecodedPayload(raw);
                          }
                        },
                        errorBuilder: (ctx, error) => Container(
                          color: const Color(0xFF1A221B),
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 34),
                              const SizedBox(height: 8),
                              const Text(
                                'Camera preview unavailable here',
                                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Pick a ticket screenshot from Gallery below or switch to Paste SMS / QR.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            width: 170,
                            height: 170,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: IconButton(
                          style: IconButton.styleFrom(backgroundColor: Colors.black45),
                          onPressed: () => _scannerController.toggleTorch(),
                          icon: const Icon(Icons.flashlight_on_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: _analyzingImage ? null : _pickAndAnalyzeGalleryImage,
                  icon: Icon(_analyzingImage ? Icons.hourglass_top_rounded : Icons.photo_library_outlined, size: 17),
                  label: Text(
                    _analyzingImage ? 'Reading QR from Image...' : 'Upload Ticket Screenshot / Photo',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ] else ...[
              TextField(
                key: const Key('paste_ticket_payload_input'),
                controller: _pasteCtrl,
                maxLines: 4,
                style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText:
                      'Paste IRCTC SMS, Flight Boarding Pass barcode (M1...), or Bus ticket details...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('decode_ticket_payload_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () => _handleDecodedPayload(_pasteCtrl.text),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                  label: const Text('Decode & Show My Ticket', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
            if (_statusError != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.coral.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.coral),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusError!,
                        style: const TextStyle(color: AppColors.coral, fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (!_showPasteMode)
                      TextButton(
                        onPressed: () => setState(() {
                          _showPasteMode = true;
                          _statusError = null;
                        }),
                        child: const Text('Paste', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: active ? AppColors.sageSoft : AppColors.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? AppColors.sage : AppColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: active ? AppColors.sageDark : AppColors.muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? AppColors.sageDark : AppColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
