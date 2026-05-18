import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/auth/domain/auth_notifier.dart';
import 'features/auth/domain/auth_state.dart';
import 'features/auth/ui/login_screen.dart';
import 'features/manifest/ui/library_screen.dart';
import 'features/player/ui/audio_player_screen.dart';
import 'features/player/ui/video_player_screen.dart';
import 'features/playlists/domain/playlist_notifier.dart';
import 'features/playlists/ui/player_screen.dart';
import 'features/playlists/ui/playlist_screen.dart';
import 'features/viewers/ui/image_viewer_screen.dart';
import 'features/viewers/ui/pdf_viewer_screen.dart';
import 'features/auth/ui/settings_screen.dart';
import 'features/auth/ui/account_screen.dart';
import 'features/auth/ui/storage_screen.dart';
import 'features/home/ui/home_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);
  
  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final isAuthenticated = authState.maybeWhen(
        authenticated: (_) => true,
        orElse: () => false,
      );
      final isLoggingIn = state.uri.path == '/login';
      
      if (!isAuthenticated && !isLoggingIn) {
        return '/login';
      }
      
      if (isAuthenticated && isLoggingIn) {
        return '/home';
      }
      
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/library',
        name: 'library',
        builder: (context, state) => const LibraryScreen(),
      ),

      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/account',
        name: 'account',
        builder: (context, state) => const AccountScreen(),
      ),
      GoRoute(
        path: '/storage',
        name: 'storage',
        builder: (context, state) => const StorageScreen(),
      ),
      // TODO: Fix player and viewer screens
      GoRoute(
        path: '/audio-player/:itemId',
        name: 'audio-player',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          return AudioPlayerScreen(itemId: itemId);
        },
      ),
      GoRoute(
        path: '/video-player/:itemId',
        name: 'video-player',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          return VideoPlayerScreen(itemId: itemId);
        },
      ),
      GoRoute(
        path: '/image-viewer/:itemId',
        name: 'image-viewer',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          return ImageViewerScreen(itemId: itemId);
        },
      ),
      GoRoute(
        path: '/playlists',
        name: 'playlists',
        builder: (context, state) => const PlaylistScreen(),
      ),
      // ✅ DETAIL ROUTE
      GoRoute(
        path: '/playlists/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return Consumer(
            builder: (context, ref, _) {
              final playlist = ref.watch(playlistByIdProvider(id));
              if (playlist == null) {
                return const Scaffold(
                  backgroundColor: Color(0xFF0f1623),
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              return PlayerScreen(playlist: playlist);
            },
          );
        },
      ),

      // GoRoute(
      //   path: '/pdf-viewer/:itemId',
      //   name: 'pdf-viewer',
      //   builder: (context, state) {
      //     final itemId = state.pathParameters['itemId']!;
      //     return PdfViewerScreen(itemId: itemId);
      //   },
      // ),
    ],
  );
});
