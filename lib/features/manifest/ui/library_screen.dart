import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/network/image_service.dart';
import '../../downloads/domain/downloads_notifier.dart';
import '../../downloads/domain/downloads_state.dart';
import '../../downloads/data/models/download_response.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _selectedFilter = 'All';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Load downloads when screen initializes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(downloadsNotifierProvider.notifier).loadDownloads();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final downloadsState = ref.watch(downloadsNotifierProvider);

    return Scaffold(
      backgroundColor: AppTheme.darkBackground,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.go('/home'),
        ),
        title: const Text(
          'Library',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              ref.read(downloadsNotifierProvider.notifier).refreshDownloads();
            },
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.darkGradient,
        ),
        child: Column(
          children: [
            // Search and Filter Section
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  // Search Bar
                  TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search your library...',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.6)),
                      prefixIcon: const Icon(Icons.search, color: AppTheme.accentPink),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.1),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (value) {
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 16),
                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'Audio', 'Video', 'Literature', 'Images']
                          .map((filter) => Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: FilterChip(
                                  label: Text(filter),
                                  selected: _selectedFilter == filter,
                                  onSelected: (selected) {
                                    setState(() {
                                      _selectedFilter = filter;
                                    });
                                  },
                                  backgroundColor: Colors.white.withOpacity(0.1),
                                  selectedColor: AppTheme.accentPink,
                                  labelStyle: TextStyle(
                                    color: _selectedFilter == filter 
                                        ? Colors.white 
                                        : Colors.white70,
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                ],
              ),
            ),
            // Content
            Expanded(
              child: downloadsState.when(
                initial: () => const _EmptyState(),
                loading: () => const _LoadingState(),
                loaded: (downloads) => _DownloadsList(
                  downloads: downloads,
                  selectedFilter: _selectedFilter,
                  searchQuery: _searchController.text,
                ),
                error: (message) => _ErrorState(message: message),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.library_music,
            size: 80,
            color: AppTheme.accentPink,
          ),
          SizedBox(height: 20),
          Text(
            'Your Library is Empty',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Ready to receive your media list!',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accentPink),
          ),
          SizedBox(height: 20),
          Text(
            'Loading your library...',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  
  const _ErrorState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.error_outline,
            size: 80,
            color: Colors.red,
          ),
          const SizedBox(height: 20),
          const Text(
            'Failed to Load Library',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 16,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _DownloadsList extends StatelessWidget {
  final List<DownloadItem> downloads;
  final String selectedFilter;
  final String searchQuery;

  const _DownloadsList({
    required this.downloads,
    required this.selectedFilter,
    required this.searchQuery,
  });

  List<DownloadItem> get _filteredDownloads {
    var filtered = downloads.where((item) {
      // Filter by type
      if (selectedFilter != 'All') {
        final postType = item.transactable.postType;
        switch (selectedFilter) {
          case 'Audio':
            if (postType != 'audio') return false;
            break;
          case 'Video':
            if (postType != 'video') return false;
            break;
          case 'Literature':
            if (postType != 'literature') return false;
            break;
          case 'Images':
            if (postType != 'image') return false;
            break;
        }
      }

      // Filter by search query
      if (searchQuery.isNotEmpty) {
        return item.transactable.title.toLowerCase().contains(searchQuery.toLowerCase());
      }

      return true;
    }).toList();

    // Sort by ID (newest first)
    filtered.sort((a, b) => b.id.compareTo(a.id));
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final filteredDownloads = _filteredDownloads;

    if (filteredDownloads.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 80,
              color: AppTheme.accentPink,
            ),
            SizedBox(height: 20),
            Text(
              'No items found',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Try adjusting your search or filter',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: filteredDownloads.length,
      itemBuilder: (context, index) {
        final item = filteredDownloads[index];
        return _DownloadItemCard(item: item);
      },
    );
  }
}

class _DownloadItemCard extends StatelessWidget {
  final DownloadItem item;

  const _DownloadItemCard({required this.item});

  IconData _getTypeIcon(String postType) {
    switch (postType) {
      case 'audio':
        return Icons.audiotrack;
      case 'video':
        return Icons.videocam;
      case 'literature':
        return Icons.menu_book;
      case 'image':
        return Icons.image;
      default:
        return Icons.description;
    }
  }

  String _getMediaTypeDescription(String postType) {
    switch (postType.toLowerCase()) {
      case 'audio':
        return 'Audio Track';
      case 'video':
        return 'Video Content';
      case 'image':
        return 'Image';
      case 'literature':
        return 'Document';
      default:
        return 'Media Content';
    }
  }

  Color _getTypeColor(String postType) {
    switch (postType) {
      case 'audio':
        return Colors.blue;
      case 'video':
        return Colors.red;
      case 'literature':
        return Colors.orange;
      case 'image':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white.withOpacity(0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          // TODO: Navigate to player/viewer
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Cover Image
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: _getTypeColor(item.transactable.postType).withOpacity(0.2),
                ),
                child: Stack(
                  children: [
                    // Default icon (always visible)
                    Center(
                      child: Icon(
                        _getTypeIcon(item.transactable.postType),
                        color: _getTypeColor(item.transactable.postType),
                        size: 30,
                      ),
                    ),
                    // Try to load cover image (overlay if successful)
                    if (item.transactable.imageUrl != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CachedNetworkImage(
                          imageUrl: ImageService.getWorkingProxyUrl(item.transactable.imageUrl!),
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          httpHeaders: {
                            'User-Agent': 'OZ-Vault-App/1.0',
                            'Accept': 'image/*',
                          },
                          placeholder: (context, url) => const SizedBox.shrink(),
                          errorWidget: (context, url, error) => const SizedBox.shrink(),
                          fadeInDuration: const Duration(milliseconds: 800),
                          fadeOutDuration: const Duration(milliseconds: 300),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.transactable.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _getMediaTypeDescription(item.transactable.postType),
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 14,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _getTypeColor(item.transactable.postType).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            item.transactable.postType.toUpperCase(),
                            style: TextStyle(
                              color: _getTypeColor(item.transactable.postType),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (item.transactable.duration != null)
                          Text(
                            item.transactable.duration!,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              // Action Button
              IconButton(
                icon: const Icon(
                  Icons.download,
                  color: AppTheme.accentPink,
                ),
                onPressed: () {
                  // TODO: Implement download functionality
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}