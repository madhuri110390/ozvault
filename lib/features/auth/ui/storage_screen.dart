import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../downloads/domain/downloads_notifier.dart';
import '../../downloads/domain/downloads_state.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class StorageScreen extends ConsumerWidget {
  const StorageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppTheme.darkBackground,
      appBar: AppBar(
        title: const Text('Storage Management'),
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/settings'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Storage Overview
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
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
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.storage_outlined,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Storage Overview',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Manage your downloaded content and storage',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 16,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),

            // Storage Statistics
            Text(
              'Storage Statistics',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    context,
                    'Downloaded Items',
                    ref.watch(downloadedItemsCountProvider).maybeWhen(
                          data: (count) => count.toString(),
                          orElse: () => '0',
                        ),
                    'items',
                    Icons.download_done,
                    AppTheme.accentBlue,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FutureBuilder<String>(
                    future: _computeUsedSpaceString(),
                    builder: (context, snapshot) {
                      final value = snapshot.data ?? '0 MB';
                      return _buildStatCard(
                        context,
                        'Storage Used',
                        value.split(' ').first,
                        value.split(' ').length > 1 ? value.split(' ')[1] : 'MB',
                        Icons.storage,
                        AppTheme.accentOrange,
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),

            // Storage Management Actions
            Text(
              'Storage Management',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),

            _buildActionCard(
              context,
              'Clear All Downloads',
              'Remove all downloaded content from your device',
              Icons.delete_forever_outlined,
              AppTheme.accentPink,
              () => _showClearDownloadsDialog(context, ref),
            ),
            const SizedBox(height: 16),

            // Removed Clear Cache card
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String title,
    String value,
    String unit,
    IconData icon,
    Color accentColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withOpacity(0.2),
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
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: accentColor,
              size: 24,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              color: Colors.white.withOpacity(0.8),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color accentColor,
    VoidCallback onTap,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withOpacity(0.2),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: accentColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.7),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.white.withOpacity(0.5),
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showClearDownloadsDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBackground,
        title: const Text(
          'Clear All Downloads',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'This will permanently delete all downloaded content from your device. This action cannot be undone.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              
              // Show loading indicator and store the navigator
              NavigatorState? navigator;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (dialogContext) {
                  navigator = Navigator.of(dialogContext, rootNavigator: true);
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.accentPink,
                    ),
                  );
                },
              );
              
              try {
                // Clear download progress state first
                ref.read(downloadProgressProvider.notifier).clearAllProgress();

                // Delete encrypted files
                try {
                  final docs = await getApplicationDocumentsDirectory();
                  final encDir = Directory('${docs.path}/encrypted');
                  if (await encDir.exists()) {
                    await for (final entity in encDir.list(recursive: false)) {
                      if (entity is File) {
                        await entity.delete();
                      }
                    }
                  }
                } catch (e) {
                  print('Error deleting files: $e');
                }
                
                // Try to clear downloads (might throw, but we continue anyway)
                try {
                  await ref.read(downloadsNotifierProvider.notifier).clearAllDownloads();
                } catch (e) {
                  print('Error clearing downloads: $e');
                }
              } catch (e) {
                print('Error in clear all: $e');
              } finally {
                // ALWAYS close the dialog
                if (navigator != null && navigator!.mounted) {
                  navigator!.pop();
                } else if (context.mounted) {
                  Navigator.of(context, rootNavigator: true).pop();
                }
                
                // Show success message
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('All downloads cleared successfully'),
                      backgroundColor: AppTheme.accentPink,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentPink,
            ),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }


  Future<String> _computeUsedSpaceString() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final encDir = Directory('${docs.path}/encrypted');
      if (!await encDir.exists()) return '0 MB';
      int total = 0;
      await for (final entity in encDir.list(recursive: false, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      if (total < 1024) return '$total B';
      if (total < 1024 * 1024) return '${(total / 1024).toStringAsFixed(1)} KB';
      if (total < 1024 * 1024 * 1024) return '${(total / (1024 * 1024)).toStringAsFixed(1)} MB';
      return '${(total / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    } catch (_) {
      return '0 MB';
    }
  }
}
