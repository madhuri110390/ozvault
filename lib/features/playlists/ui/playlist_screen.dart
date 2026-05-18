import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../domain/playlist_notifier.dart';
import '../data/models/playlist_model.dart';

class PlaylistScreen extends ConsumerWidget {
  const PlaylistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playlistNotifierProvider);
    return Scaffold(
      backgroundColor: const Color(0xFF0d1117),
      appBar: AppBar(
        title: const Text('Playlists'),
        backgroundColor: const Color(0xFF161c27),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _PlaylistErrorView(
          error: e,
          onRetry: () => ref.invalidate(playlistNotifierProvider),
        ),
        data: (playlists) => playlists.isEmpty
            ? const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.queue_music, size: 64, color: Colors.white24),
              SizedBox(height: 16),
              Text('No playlists yet',
                  style: TextStyle(color: Colors.white54, fontSize: 16)),
            ],
          ),
        )
            : GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.75,
          ),
          itemCount: playlists.length,
          itemBuilder: (ctx, i) => _PlaylistCard(playlist: playlists[i]),
        ),
      ),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  final PlaylistModel playlist;
  const _PlaylistCard({required this.playlist});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // ── Navigate to detail screen ─────────────────────────────────────
      onTap: () => context.push('/playlists/${playlist.id}'),
      child: Card(
        color: const Color(0xFF1a2332),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Cover image ────────────────────────────────────────────
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                playlist.image != null
                    ? CachedNetworkImage(
                  imageUrl: playlist.image!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const _ImgPlaceholder(),
                  placeholder: (_, __) => const _ImgPlaceholder(),
                )
                    : const _ImgPlaceholder(),

                // Dark gradient at bottom
                Positioned(
                  bottom: 0, left: 0, right: 0,
                  child: Container(
                    height: 40,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                  ),
                ),

                // Duration pill
                Positioned(
                  bottom: 8, left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      playlist.duration,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),

                // Track count badge
                Positioned(
                  top: 8, right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.queue_music, size: 11, color: Colors.white70),
                        const SizedBox(width: 3),
                        Text(
                          '${playlist.trackCount}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ]),
            ),

            // ── Info ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.name,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text('by ${playlist.creator}',
                      style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.music_note, color: Colors.white38, size: 12),
                    const SizedBox(width: 3),
                    Text('${playlist.songCount}',
                        style: const TextStyle(color: Colors.white38, fontSize: 11)),
                    const SizedBox(width: 8),
                    const Icon(Icons.videocam, color: Colors.white38, size: 12),
                    const SizedBox(width: 3),
                    Text('${playlist.videoCount}',
                        style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  ]),
                  const SizedBox(height: 3),
                  Text('${playlist.createdAt}',
                      style: const TextStyle(color: Colors.white24, fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImgPlaceholder extends StatelessWidget {
  const _ImgPlaceholder();
  @override
  Widget build(BuildContext context) => Container(
      color: Colors.white10,
      child: const Icon(Icons.queue_music, color: Colors.white24, size: 40));
}

class _PlaylistErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const _PlaylistErrorView({required this.error, required this.onRetry});

  bool get _isOffline {
    final e = error;
    if (e is SocketException) return true;
    if (e is DioException) {
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        return true;
      }
      if (e.error is SocketException) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final offline = _isOffline;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              offline ? Icons.wifi_off : Icons.error_outline,
              color: Colors.white70,
              size: 60,
            ),
            const SizedBox(height: 18),
            Text(
              offline ? 'No Internet Connection' : 'Something went wrong',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              offline
                  ? 'Your playlists are not available offline.\nPlease check your connection and try again.'
                  : 'We couldn\'t load your playlists.\nPlease try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, fontSize: 14),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFe91e8c),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}