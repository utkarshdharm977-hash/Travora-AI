import 'package:flutter/material.dart';
import 'package:tripcraft_ai/services/place_media_service.dart';

class SmartPlaceImage extends StatefulWidget {
  const SmartPlaceImage({
    super.key,
    required this.placeQuery,
    required this.fallbackAsset,
    this.cityHint,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  final String placeQuery;
  final String fallbackAsset;
  final String? cityHint;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  State<SmartPlaceImage> createState() => _SmartPlaceImageState();
}

class _SmartPlaceImageState extends State<SmartPlaceImage> {
  String? _networkUrl;

  @override
  void initState() {
    super.initState();
    _loadThumb();
  }

  @override
  void didUpdateWidget(covariant SmartPlaceImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeQuery != widget.placeQuery || oldWidget.cityHint != widget.cityHint) {
      _networkUrl = null;
      _loadThumb();
    }
  }

  Future<void> _loadThumb() async {
    final url = await PlaceMediaService.fetchBestThumbnailUrl(
      widget.placeQuery,
      cityHint: widget.cityHint,
    );
    if (!mounted || url == null || url.isEmpty) return;
    setState(() => _networkUrl = url);
  }

  @override
  Widget build(BuildContext context) {
    final assetImg = Image.asset(
      widget.fallbackAsset,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
    );

    if (_networkUrl == null) return assetImg;

    return Image.network(
      _networkUrl!,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return assetImg;
      },
      errorBuilder: (_, _, _) => assetImg,
    );
  }
}
