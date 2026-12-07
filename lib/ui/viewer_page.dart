import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/post.dart';
import '../services/follow_store.dart';

/// Viewer post: geser kiri/kanan (PageView) untuk pindah post.
///
/// Hemat internet (aturan Fiz):
/// - Foto: tampilkan preview dulu; foto besar (sample_url) BARU dimuat
///   saat halaman ini aktif (sudah digeser ke foto itu). Halaman yang
///   belum aktif tidak memuat apa-apa selain preview grid.
/// - Video: TIDAK dimuat sama sekali sampai tombol Play besar ditekan.
///   Sebelum itu hanya poster (preview) yang tampil.
class ViewerPage extends StatefulWidget {
  const ViewerPage({
    super.key,
    required this.posts,
    required this.initialIndex,
    required this.followStore,
    required this.onTagSearch,
    this.mediaUrl,
  });

  final List<SankakuPost> posts;
  final int initialIndex;
  final FollowStore followStore;
  final void Function(String tag) onTagSearch;

  /// Pemeta URL media (lewat proxy kalau proxy diisi).
  /// null = pakai URL asli apa adanya.
  final String Function(String)? mediaUrl;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late final PageController _pageController;
  late int _index;
  Set<String> _followed = {};

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    _loadFollowed();
  }

  Future<void> _loadFollowed() async {
    final tags = await widget.followStore.load();
    if (mounted) setState(() => _followed = tags.toSet());
  }

  Future<void> _toggleFollow(String tag) async {
    final clean = normalizeTag(tag);
    if (_followed.contains(clean)) {
      await widget.followStore.unfollow(clean);
    } else {
      await widget.followStore.follow(clean);
    }
    await _loadFollowed();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.posts[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('${_index + 1} / ${widget.posts.length}'),
        actions: [
          Chip(
            label: Text(post.ratingLabel),
            backgroundColor: Colors.grey[850],
            labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Unduh file asli',
            onPressed: () => _download(context, post),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.posts.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final p = widget.posts[i];
                return _ViewerPostPage(
                  post: p,
                  isActive: i == _index,
                  mediaUrl: widget.mediaUrl,
                );
              },
            ),
          ),
          _infoBar(context, post),
        ],
      ),
    );
  }

  Future<void> _download(BuildContext context, SankakuPost post) async {
    final url = post.fileUrl.isNotEmpty ? post.fileUrl : post.sampleUrl;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa membuka unduhan.')),
      );
    }
  }

  Widget _infoBar(BuildContext context, SankakuPost post) {
    final groups = <String, List<SankakuTag>>{};
    for (final tag in post.tags) {
      groups.putIfAbsent(tag.groupLabel, () => []).add(tag);
    }
    return Container(
      color: Colors.grey[900],
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.favorite, size: 16, color: Colors.white70),
                const SizedBox(width: 4),
                Text('${post.favCount}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(width: 16),
                const Icon(Icons.star, size: 16, color: Colors.white70),
                const SizedBox(width: 4),
                Text('Skor ${post.totalScore}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(width: 16),
                Text('${post.width}×${post.height}',
                    style: const TextStyle(color: Colors.white70)),
                if (post.authorName.isNotEmpty) ...[
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      post.authorName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            for (final entry in groups.entries) ...[
              Text(entry.key,
                  style: const TextStyle(
                      color: Colors.white54, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final tag in entry.value)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ActionChip(
                          label: Text(tag.label),
                          backgroundColor: Colors.grey[800],
                          labelStyle: const TextStyle(
                              color: Colors.white, fontSize: 12),
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onTagSearch(tag.name);
                          },
                        ),
                        IconButton(
                          icon: Icon(
                            _followed.contains(tag.name)
                                ? Icons.check_circle
                                : Icons.add_circle_outline,
                            size: 20,
                          ),
                          tooltip: _followed.contains(tag.name)
                              ? 'Berhenti mengikuti ${tag.name}'
                              : 'Ikuti ${tag.name}',
                          onPressed: () => _toggleFollow(tag.name),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

/// Satu halaman viewer. [isActive] = halaman sedang dibuka.
/// Foto besar / video HANYA dimuat saat aktif.
class _ViewerPostPage extends StatefulWidget {
  const _ViewerPostPage({
    required this.post,
    required this.isActive,
    this.mediaUrl,
  });
  final SankakuPost post;
  final bool isActive;

  /// Pemeta URL media (lewat proxy kalau proxy diisi).
  final String Function(String)? mediaUrl;

  String _url(String raw) =>
      mediaUrl != null ? mediaUrl!(raw) : raw;

  @override
  State<_ViewerPostPage> createState() => _ViewerPostPageState();
}

class _ViewerPostPageState extends State<_ViewerPostPage> {
  bool _loadFull = false;
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  bool _videoPlaying = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _loadFull = true;
  }

  @override
  void didUpdateWidget(covariant _ViewerPostPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !_loadFull) {
      setState(() => _loadFull = true);
    }
    if (!widget.isActive) {
      _videoController?.pause();
      if (_videoPlaying) setState(() => _videoPlaying = false);
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _playVideo() async {
    // Video BARU dibuat controller-nya di sini (setelah Play ditekan),
    // jadi sebelum itu tidak ada byte video yang diunduh.
    final rawUrl = widget.post.sampleUrl.isNotEmpty
        ? widget.post.sampleUrl
        : widget.post.fileUrl;
    final url = widget._url(rawUrl);
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _videoController = controller;
    await controller.initialize();
    await controller.setLooping(true);
    if (!mounted) return;
    setState(() => _videoReady = true);
    await controller.play();
    if (mounted) setState(() => _videoPlaying = true);
  }

  Future<void> _toggleVideo() async {
    final c = _videoController;
    if (c == null || !_videoReady) return;
    if (c.value.isPlaying) {
      await c.pause();
      if (mounted) setState(() => _videoPlaying = false);
    } else {
      await c.play();
      if (mounted) setState(() => _videoPlaying = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    if (post.isVideo) return _buildVideo(context, post);
    return _buildImage(context, post);
  }

  Widget _buildImage(BuildContext context, SankakuPost post) {
    return InteractiveViewer(
      minScale: 1,
      maxScale: 4,
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Preview dulu (sudah di-cache dari grid).
            CachedNetworkImage(
              imageUrl: widget._url(post.previewUrl),
              fit: BoxFit.contain,
              placeholder: (context, url) => const CircularProgressIndicator(
                color: Colors.orange,
              ),
              errorWidget: (context, url, error) =>
                  const Icon(Icons.broken_image, color: Colors.white38),
            ),
            // Foto besar hanya saat halaman aktif.
            if (_loadFull)
              Image.network(
                widget._url(post.sampleUrl),
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) {
                  // Selama foto besar dimuat, preview tetap tampil
                  // di bawahnya (Stack) — layar tidak pernah kosong.
                  if (progress == null) return child;
                  return const SizedBox.shrink();
                },
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo(BuildContext context, SankakuPost post) {
    final controller = _videoController;
    return GestureDetector(
      onTap: _videoReady ? _toggleVideo : _playVideo,
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            CachedNetworkImage(
              imageUrl: widget._url(post.previewUrl),
              fit: BoxFit.contain,
              placeholder: (context, url) => const CircularProgressIndicator(
                color: Colors.orange,
              ),
              errorWidget: (context, url, error) =>
                  const Icon(Icons.broken_image, color: Colors.white38),
            ),
            if (_videoReady && controller != null)
              AspectRatio(
                aspectRatio: controller.value.aspectRatio == 0
                    ? 16 / 9
                    : controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
            if (!_videoReady)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.play_circle_fill,
                      size: 72, color: Colors.white),
                  const SizedBox(height: 8),
                  Text(
                    formatDuration(post.durationSeconds) ?? 'Video',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const Text(
                    'Ketuk untuk memutar',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              )
            else if (!_videoPlaying)
              const Icon(Icons.play_circle_fill,
                  size: 72, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}
