import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/post.dart';

/// Kartu preview di grid.
///
/// - Foto/GIF/video semuanya tampil sebagai preview dulu (preview_url).
/// - Video: badge "VIDEO" kiri atas + badge durasi kecil kanan bawah
///   (hanya kalau durasi diketahui dari API — jangan mengarang).
/// - GIF: badge "GIF" kiri atas.
/// - Tekan lama pada kartu VIDEO: [onPeek] (jendela preview diperbesar).
/// - Ketuk: [onOpen] (buka viewer).
class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.onOpen,
    this.onPeek,
    this.mediaUrl,
  });

  final SankakuPost post;
  final VoidCallback onOpen;
  final VoidCallback? onPeek;

  /// Pemeta URL media (lewat proxy kalau proxy diisi).
  /// null = pakai URL asli apa adanya.
  final String Function(String)? mediaUrl;

  @override
  Widget build(BuildContext context) {
    final duration = formatDuration(post.durationSeconds);
    final previewUrl =
        mediaUrl != null ? mediaUrl!(post.previewUrl) : post.previewUrl;
    final card = Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: previewUrl,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: Colors.grey[850],
            alignment: Alignment.center,
            child: const Icon(Icons.image, color: Colors.white38),
          ),
          errorWidget: (context, url, error) => Container(
            color: Colors.grey[850],
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image, color: Colors.white38),
          ),
        ),
        if (post.isVideo)
          const Positioned(
            top: 6,
            left: 6,
            child: _Badge(text: '▶ VIDEO', color: Colors.black87),
          ),
        if (post.isGif)
          const Positioned(
            top: 6,
            left: 6,
            child: _Badge(text: 'GIF', color: Colors.black87),
          ),
        if (post.isVideo && duration != null)
          Positioned(
            bottom: 6,
            right: 6,
            child: _Badge(text: '▶ $duration', color: Colors.black87),
          ),
        if (post.isVideo)
          const Positioned(
            bottom: 6,
            left: 6,
            child: Icon(Icons.play_circle_fill,
                color: Colors.white70, size: 22),
          ),
      ],
    );

    return GestureDetector(
      onTap: onOpen,
      // Tekan lama HANYA untuk video: buka jendela preview diperbesar.
      // Foto/GIF tidak bereaksi terhadap tekan lama.
      onLongPress: post.isVideo ? onPeek : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: card,
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
