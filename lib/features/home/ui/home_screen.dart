import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../auth/data/models/login_response.dart';
import '../../downloads/domain/downloads_notifier.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/network/image_service.dart';
import '../../auth/domain/auth_notifier.dart';
import '../../auth/domain/auth_state.dart';
import 'package:image_picker/image_picker.dart';
import '../../playlists/ui/playlist_screen.dart';
String getUsername(String input) {
  if (input.isEmpty) return '';

  return input.startsWith('@')
      ? input.substring(1).split(':').first
      : input.split(':').first;
}
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  // String _currentView = 'home';
  // final List<Map<String, String>> _playlists = [];

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('OZ Vault'),
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        // leading: _currentView == 'playlists'
        //     ? IconButton(
        //   icon: const Icon(Icons.arrow_back, color: Colors.white),
        //   onPressed: () => setState(() => _currentView = 'home'),
        // )
        //   : null,
      ),
      body: authState.when(
        initial: () => const Center(child: CircularProgressIndicator()),
        loading: () => const Center(child: CircularProgressIndicator()),
        authenticated: (user) => _buildAuthenticatedContent(context, ref, user),
        unauthenticated: () => const Center(child: Text('Not authenticated')),
        error: (message) => Center(child: Text('Error: $message')),
      ),
    );
  }

  Widget _buildAuthenticatedContent(BuildContext context, WidgetRef ref, user) {
    return SafeArea(
      child: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.darkGradient,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero Welcome Section
              Container(
                width: double.infinity,
                height: 280, // Fixed height to ensure visibility
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: AppTheme.yellowToDarkYellowGradient,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accentYellow.withOpacity(0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      // Top section with greeting
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome back,',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.9),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                getUsername(user.username),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                          // Settings Icon
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.2),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: IconButton(
                              icon: const Icon(
                                Icons.settings_outlined,
                                color: Colors.white,
                                size: 22,
                              ),
                              onPressed: () => context.go('/settings'),
                            ),
                          ),

                        ],
                      ),
                      const SizedBox(height: 30),
                      // Profile section
                      Row(
                        children: [
                          // Profile Picture with better styling
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withOpacity(0.4),
                                width: 4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.2),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 40,
                              backgroundColor: Colors.white.withOpacity(0.1),
                              child: Container(
                                width: 80,
                                height: 80,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      AppTheme.accentYellow.withOpacity(0.8),
                                      AppTheme.accentDarkYellow.withOpacity(
                                          0.8),
                                    ],
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: user.avatarUrl != null && user.avatarUrl!.isNotEmpty
                                    ? ClipOval(
                                        child: CachedNetworkImage(
                                          imageUrl: ImageService
                                              .getWorkingProxyUrl(
                                              user.avatarUrl!),
                                          width: 80,
                                          height: 80,
                                          fit: BoxFit.cover,
                                          httpHeaders: const {
                                            'User-Agent': 'OZ-Vault-App/1.0',
                                            'Accept': 'image/*',
                                          },
                                          placeholder: (context,
                                              url) => const Center(
                                            child: Icon(
                                              Icons.person,
                                              size: 40,
                                              color: Colors.white,
                                            ),
                                          ),
                                          errorWidget: (context, url,
                                              error) => const Center(
                                            child: Icon(
                                              Icons.person,
                                              size: 40,
                                              color: Colors.white,
                                            ),
                                          ),
                                          fadeInDuration: const Duration(
                                              milliseconds: 800),
                                          fadeOutDuration: const Duration(
                                              milliseconds: 300),
                                        ),
                                      )
                                    : const Center(
                                        child: Icon(
                                          Icons.person,
                                          size: 40,
                                          color: Colors.white,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          // Wallet balance
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.2),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.1),
                                    blurRadius: 15,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(
                                              12),
                                        ),
                                        child: const Icon(
                                          Icons.account_balance_wallet_outlined,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Wallet',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.8),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '\$${user.walletAmount.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),

              // Quick Stats Section
              Text(
                'Your Dashboard',
                style: Theme
                    .of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme
                      .of(context)
                      .colorScheme
                      .onSurface,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildStatCardWidget(
                      context,
                      'Total Downloads',
                      Icons.download_done,
                      AppTheme.accentBlue,
                      Consumer(builder: (context, ref, _) {
                        final countAsync = ref.watch(downloadedItemsCountProvider);
                        return countAsync.when(
                          data: (count) => Text(
                            count.toString(),
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.accentBlue,
                            ),
                          ),
                          loading: () => const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          error: (_, __) => Text(
                            '0',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.accentBlue,
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildStatCardWidget(
                      context,
                      'Storage Used',
                      Icons.storage,
                      AppTheme.accentOrange,
                      FutureBuilder<String>(
                        future: _computeUsedSpaceString(),
                        builder: (context, snapshot) {
                          final value = snapshot.data ?? '0 B';
                          return Text(
                            value,
                            style: Theme
                                .of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.accentOrange,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 30),

              // Quick Actions Section
              Text(
                'Quick Actions',
                style: Theme
                    .of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme
                      .of(context)
                      .colorScheme
                      .onSurface,
                ),
              ),
              const SizedBox(height: 16),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 0.9,
                children: [
                  _buildActionCard(
                    context,
                    'My Library',
                    'Browse your content',
                    Icons.library_music,
                    AppTheme.accentPurple,
                        () => context.go('/library'),
                  ),
                  _buildActionCard(
                    context,
                    'Playlists',
                    'Browse your playlists',
                    Icons.queue_music,
                    AppTheme.accentPink,
                        () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const PlaylistScreen()),
                    ),
                  ),
                ],
              ),

              // Add bottom padding to prevent overlap with system UI
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(BuildContext context,
      String title,
      String value,
      IconData icon,
      Color color,) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme
                  .of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: Theme
                    .of(context)
                    .colorScheme
                    .onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme
                  .of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCardWidget(BuildContext context,
      String title,
      IconData icon,
      Color color,
      Widget valueWidget,) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme
                  .of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color: Theme
                    .of(context)
                    .colorScheme
                    .onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            valueWidget,
          ],
        ),
      ),
    );
  }

  Future<String> _computeUsedSpaceString() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final encDir = Directory('${docs.path}/encrypted');
      if (!await encDir.exists()) return '0 B';
      int total = 0;
      await for (final entity in encDir.list(
          recursive: false, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      return _formatBytes(total);
    } catch (_) {
      return '0 B';
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Widget _buildActionCard(BuildContext context,
      String title,
      String subtitle,
      IconData icon,
      Color color,
      VoidCallback onTap,) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withOpacity(0.1),
                color.withOpacity(0.05),
              ],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: Theme
                    .of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme
                      .of(context)
                      .colorScheme
                      .onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme
                    .of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(
                  color: Theme
                      .of(context)
                      .colorScheme
                      .onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

// Widget _buildPlaylistView() {
//   return SafeArea(
//     child: Container(
//       decoration: const BoxDecoration(gradient: AppTheme.darkGradient),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // Header row with Create button
//           // TO:
//           Padding(
//             padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//
//                 // if (_playlists.isNotEmpty) ...[
//                 //   const SizedBox(height: 12),
//                 // ],
//               ],
//             ),
//           ),
//           // Body
//           Expanded(
//             child: _playlists.isEmpty
//                 ? Center(
//               child: Column(
//                 mainAxisAlignment: MainAxisAlignment.center,
//                 children: [
//                   Container(
//                     width: 100, height: 100,
//                     decoration: BoxDecoration(
//                       color: Colors.white.withOpacity(0.08),
//                       shape: BoxShape.circle,
//                     ),
//                     child: const Icon(
//                         Icons.queue_music, color: Colors.white38, size: 48),
//                   ),
//                   const SizedBox(height: 24),
//                   const Text('No playlists yet',
//                       style: TextStyle(color: Colors.white,
//                           fontSize: 20,
//                           fontWeight: FontWeight.bold)),
//                   const SizedBox(height: 10),
//                   const Padding(
//                     padding: EdgeInsets.symmetric(horizontal: 40),
//                   ),
//                   const SizedBox(height: 32),
//                 ],
//               ),
//             )
//                 : Padding(
//               padding: const EdgeInsets.all(16),
//               // child: GridView.builder(
//               //   gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
//               //     crossAxisCount: 2,
//               //     crossAxisSpacing: 16,
//               //     mainAxisSpacing: 16,
//               //     childAspectRatio: 0.75,
//               //   ),
//               //   // itemCount: _playlists.length,
//               //   // itemBuilder: (context, index) {
//               //   //   final playlist = _playlists[index];
//               //   //   return Card(
//               //   //     color: const Color(0xFF1A2332),
//               //   //     shape: RoundedRectangleBorder(
//               //   //         borderRadius: BorderRadius.circular(12)),
//               //   //     child: Column(
//               //   //       crossAxisAlignment: CrossAxisAlignment.start,
//               //   //       children: [
//               //   //         Container(
//               //   //           height: 120,
//               //   //           decoration: const BoxDecoration(
//               //   //             color: Colors.white12,
//               //   //             borderRadius: BorderRadius.vertical(
//               //   //                 top: Radius.circular(12)),
//               //   //           ),
//               //   //           child: const Center(
//               //   //             child: Icon(
//               //   //                 Icons.music_note, color: Colors.white38,
//               //   //                 size: 40),
//               //   //           ),
//               //   //         ),
//               //   //         Padding(
//               //   //           padding: const EdgeInsets.all(10),
//               //   //           child: Column(
//               //   //             crossAxisAlignment: CrossAxisAlignment.start,
//               //   //             children: [
//               //   //               Text(playlist['name']!,
//               //   //                   style: const TextStyle(color: Colors.white,
//               //   //                       fontWeight: FontWeight.bold)),
//               //   //               const SizedBox(height: 4),
//               //   //               Text(
//               //   //                   '${playlist['songs']}  •  ${playlist['videos']}',
//               //   //                   style: const TextStyle(
//               //   //                       color: Colors.white54, fontSize: 11)),
//               //   //               const SizedBox(height: 4),
//               //   //               Text('Created ${playlist['created']}',
//               //   //                   style: const TextStyle(
//               //   //                       color: Colors.white38, fontSize: 10)),
//               //   //             ],
//               //   //           ),
//               //   //         ),
//               //   //       ],
//               //   //     ),
//               //   //   );
//               //   // },
//               // ),
//             ),
//           ),
//         ],
//       ),
//     ),
//   );
// }
}