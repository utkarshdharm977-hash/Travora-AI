import 'package:flutter/material.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/place_media_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

void showPlaceReviewSheet({
  required BuildContext context,
  required ItineraryActivity activity,
  required String destination,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PlaceReviewSheetContent(
      activity: activity,
      destination: destination,
    ),
  );
}

class _PlaceReviewSheetContent extends StatefulWidget {
  const _PlaceReviewSheetContent({
    required this.activity,
    required this.destination,
  });

  final ItineraryActivity activity;
  final String destination;

  @override
  State<_PlaceReviewSheetContent> createState() => _PlaceReviewSheetContentState();
}

class _PlaceReviewSheetContentState extends State<_PlaceReviewSheetContent> {
  late Future<PlaceReviewBundle> _mediaFuture;

  @override
  void initState() {
    super.initState();
    _loadMedia();
  }

  void _loadMedia() {
    _mediaFuture = PlaceMediaService.fetchRealPlaceMedia(
      activityTitle: widget.activity.title,
      location: widget.activity.location,
      destination: widget.destination,
    );
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.parse(rawUrl);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  }

  void _openFullPhoto(PlacePhoto photo) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: Image.network(
                  photo.fullUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) {
                    if (progress == null) return child;
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  },
                  errorBuilder: (_, _, _) => Image.network(photo.thumbUrl, fit: BoxFit.contain),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      photo.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Original photo via ${photo.sourceLabel}',
                      style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openInlineVideoPlayer(PlaceVideo video) {
    showDialog<void>(
      context: context,
      builder: (_) => _InlineVideoDialog(video: video),
    );
  }

  @override
  Widget build(BuildContext context) {
    final act = widget.activity;
    final city = widget.destination.split(',').first.trim();

    return Container(
      height: MediaQuery.of(context).size.height * 0.86,
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).padding.bottom + 16),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      act.title,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'serif',
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${act.location}, $city · Est. ₹${act.estimatedCost.toStringAsFixed(0)}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SoftPillBadge(
                label: '${act.safetyScore}% Safe',
                color: act.safetyScore >= 92 ? AppColors.sage : AppColors.amber,
                icon: Icons.verified_outlined,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.sageSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.tips_and_updates_outlined, size: 16, color: AppColors.sage),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    act.insiderTip,
                    style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<PlaceReviewBundle>(
              future: _mediaFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: AppColors.sage),
                        SizedBox(height: 12),
                        Text(
                          'Fetching original photos & real videos...',
                          style: TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }

                if (snapshot.hasError || !snapshot.hasData) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off_rounded, color: AppColors.muted, size: 32),
                        const SizedBox(height: 8),
                        const Text(
                          'Could not load live media right now.',
                          style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.sage, foregroundColor: Colors.white),
                          onPressed: () => setState(_loadMedia),
                          icon: const Icon(Icons.refresh, size: 17),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }

                final bundle = snapshot.data!;
                return ListView(
                  children: [
                    // 1. Original Photos Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Original Photos',
                          style: TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          bundle.photos.isEmpty ? 'Live lookup' : '${bundle.photos.length} real photos',
                          style: const TextStyle(color: AppColors.sage, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (bundle.photos.isEmpty)
                      CleanCard(
                        padding: const EdgeInsets.all(14),
                        backgroundColor: AppColors.bg,
                        child: Row(
                          children: [
                            const Icon(Icons.photo_library_outlined, color: AppColors.muted, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'No Wikimedia Commons photo indexed for "${bundle.placeName}". Open Google Maps below for real visitor photos.',
                                style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      SizedBox(
                        height: 164,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: bundle.photos.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, idx) {
                            final photo = bundle.photos[idx];
                            return GestureDetector(
                              onTap: () => _openFullPhoto(photo),
                              child: Container(
                                width: 210,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.network(
                                        photo.thumbUrl,
                                        fit: BoxFit.cover,
                                        loadingBuilder: (_, child, progress) {
                                          if (progress == null) return child;
                                          return Container(
                                            color: AppColors.bg,
                                            alignment: Alignment.center,
                                            child: const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.sage),
                                            ),
                                          );
                                        },
                                        errorBuilder: (_, _, _) => Container(
                                          color: AppColors.bg,
                                          alignment: Alignment.center,
                                          child: const Icon(Icons.broken_image_outlined, color: AppColors.muted),
                                        ),
                                      ),
                                      Container(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.72)],
                                            stops: const [0.45, 1.0],
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        top: 8,
                                        right: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.55),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.zoom_in_rounded, color: Colors.white, size: 12),
                                              SizedBox(width: 3),
                                              Text('Real', style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700)),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        left: 10,
                                        right: 10,
                                        bottom: 8,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              photo.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                                            ),
                                            Text(
                                              photo.sourceLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Colors.white70, fontSize: 9.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                    const SizedBox(height: 16),

                    // 2. Original Videos Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Real Videos & Vlogs',
                          style: TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          bundle.videos.isEmpty ? 'Open YouTube' : '${bundle.videos.length} real videos',
                          style: const TextStyle(color: AppColors.sage, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (bundle.videos.isEmpty)
                      CleanCard(
                        padding: const EdgeInsets.all(14),
                        backgroundColor: AppColors.bg,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Watch real traveler videos of ${bundle.placeName} directly on YouTube or Google Maps:',
                              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.sage,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                                ),
                                icon: const Icon(Icons.play_circle_outline, size: 18),
                                label: Text('Watch ${bundle.placeName} Videos on YouTube'),
                                onPressed: () => _openExternalUrl(bundle.youtubeSearchUrl),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...bundle.videos.map((video) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            onTap: () {
                              if (video.isDirectPlayable) {
                                _openInlineVideoPlayer(video);
                              } else {
                                _openExternalUrl(video.videoUrl);
                              }
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: CleanCard(
                              padding: const EdgeInsets.all(10),
                              backgroundColor: AppColors.bg,
                              borderRadius: 16,
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 108,
                                      height: 68,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (video.thumbnailUrl.isNotEmpty)
                                            Image.network(
                                              video.thumbnailUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Container(
                                                color: AppColors.ink,
                                                child: const Icon(Icons.videocam_outlined, color: Colors.white70),
                                              ),
                                            )
                                          else
                                            Container(
                                              color: const Color(0xFF1F2B21),
                                              child: const Icon(Icons.video_library_rounded, color: Colors.white70, size: 28),
                                            ),
                                          Center(
                                            child: Container(
                                              width: 30,
                                              height: 30,
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.65),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                                            ),
                                          ),
                                          if (video.durationLabel != null)
                                            Positioned(
                                              right: 4,
                                              bottom: 4,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.78),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  video.durationLabel!,
                                                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          video.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${video.channelOrAuthor} · ${video.isDirectPlayable ? "Play In-App" : "Open YouTube"}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: AppColors.sage, fontSize: 10.5, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),

                    if (bundle.wikiSummary != null && bundle.wikiSummary!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Verified Place Info (Wikipedia)',
                        style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      CleanCard(
                        padding: const EdgeInsets.all(12),
                        backgroundColor: AppColors.bg,
                        child: Text(
                          bundle.wikiSummary!,
                          style: const TextStyle(color: AppColors.ink, fontSize: 12, height: 1.45),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // 3. Direct Google Maps Reviews & YouTube Vlogs Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.ink,
                              side: const BorderSide(color: AppColors.border),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                            ),
                            icon: const Icon(Icons.map_outlined, size: 17, color: AppColors.sage),
                            label: const Text('Maps Reviews', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            onPressed: () => _openExternalUrl(bundle.googleMapsUrl),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.sage,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                            ),
                            icon: const Icon(Icons.ondemand_video_rounded, size: 17),
                            label: const Text('All Real Videos', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            onPressed: () => _openExternalUrl(bundle.youtubeSearchUrl),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineVideoDialog extends StatefulWidget {
  const _InlineVideoDialog({required this.video});
  final PlaceVideo video;

  @override
  State<_InlineVideoDialog> createState() => _InlineVideoDialogState();
}

class _InlineVideoDialogState extends State<_InlineVideoDialog> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _initialized = true);
        _controller.play();
      }).catchError((Object e) {
        if (!mounted) return;
        setState(() => _error = e.toString());
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF141A15),
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: _initialized && _controller.value.aspectRatio > 0 ? _controller.value.aspectRatio : 16 / 9,
                child: _error != null
                    ? Center(
                        child: Text(
                          'Stream unavailable on device.\nUse "All Real Videos" for YouTube.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      )
                    : _initialized
                        ? Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              VideoPlayer(_controller),
                              VideoProgressIndicator(_controller, allowScrubbing: true),
                            ],
                          )
                        : const Center(child: CircularProgressIndicator(color: Colors.white)),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.video.channelOrAuthor,
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
                if (_initialized)
                  IconButton(
                    style: IconButton.styleFrom(backgroundColor: AppColors.sage),
                    icon: Icon(
                      _controller.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () {
                      setState(() {
                        if (_controller.value.isPlaying) {
                          _controller.pause();
                        } else {
                          _controller.play();
                        }
                      });
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
