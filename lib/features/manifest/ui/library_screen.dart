import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/network/image_service.dart';
import '../../downloads/domain/downloads_notifier.dart';
import '../../downloads/data/models/download_response.dart';
import '../../downloads/data/database/database.dart';
import '../../downloads/data/database/items_dao.dart';
import '../../downloads/data/models/local_item.dart';
import '../../manifest/domain/manifest_notifier.dart';
import '../../manifest/data/models/download_item.dart' as manifest_models;
import '../../../core/crypto/crypto_service.dart';
import '../../../core/storage/secure_storage_service.dart';
import 'dart:io';
import 'dart:core';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _selectedFilter = 'All';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool get offline => Uri.base.queryParameters['offline'] == 'true';
  List<Item> _offlineItems = [];
  bool _offlineLoaded = false;

  Future<void> _loadOfflineLibrary() async {
    try {
      final dao = ref.read(itemsDaoProvider);
      var items = await dao.getAllItems();

      // Clean up and reset any dangling downloading items in the database
      final stuck = items.where((e) => e.status == ItemStatus.downloading.name).toList();
      if (stuck.isNotEmpty) {
        for (final s in stuck) {
          debugPrint('Resetting dangling downloading item: ${s.id} to failed');
          await dao.updateItemStatus(s.id, ItemStatus.failed);
        }
        // Re-fetch the updated items list
        items = await dao.getAllItems();
      }

      // One-time repair: items downloaded before the coverUrl fix
      // have null coverUrl. Nothing we can do without the API response,
      // but at least reset status so user can re-download cleanly.
      // Remove this block after one release cycle.
      final broken = items.where((e) =>
      e.status == ItemStatus.downloaded.name && e.coverUrl == null);
      if (broken.isNotEmpty) {
        for (final b in broken) {
          // Keep the file, just clear so UI shows music-note cleanly
          // User can re-download to get cover.
          debugPrint('Item ${b.id} has null coverUrl — marking for re-download');
        }
      }

      if (mounted) {
        setState(() {
          _offlineItems = items
              .where((e) => e.status == ItemStatus.downloaded.name)
              .toList();
          _offlineLoaded = true;
        });
      }
    } catch (e) {
      debugPrint('Offline library error: $e');
      if (mounted) setState(() => _offlineLoaded = true);
    }
  }

  @override
  void initState() {
    super.initState();
    // Load downloads when screen initializes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Always populate the offline list so we have a fallback ready before
      // any network call resolves (or fails on a Failed host lookup).
      _loadOfflineLibrary();

      final state = ref.read(downloadsNotifierProvider);
      state.maybeWhen(
        loaded: (_) => null,
        orElse: () {
          ref.read(downloadsNotifierProvider.notifier).loadDownloads();
        },
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (_searchFocusNode.hasFocus) {
      _searchFocusNode.unfocus();
      return;
    }
    if (_searchController.text.isNotEmpty) {
      setState(() => _searchController.clear());
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloadsState = ref.watch(downloadsNotifierProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: AppTheme.darkBackground,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: _handleBack,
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
                _loadOfflineLibrary();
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
                      focusNode: _searchFocusNode,
                      style: const TextStyle(color: Colors.white),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search your library...',
                        hintStyle:
                        TextStyle(color: Colors.white.withOpacity(0.6)),
                        prefixIcon: const Icon(Icons.search,
                            color: AppTheme.accentPink),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                          icon: const Icon(Icons.clear,
                              color: Colors.white70),
                          onPressed: () {
                            setState(() => _searchController.clear());
                            _searchFocusNode.unfocus();
                          },
                        )
                            : null,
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
                        children: [
                          'All',
                          'Audio',
                          'Video',
                          'Literature',
                          'Images'
                        ]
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
                            backgroundColor:
                            Colors.white.withOpacity(0.1),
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
                child: Builder(builder: (context) {
                  final filteredOffline = _offlineItems.where((e) {
                    if (_selectedFilter == 'All') return true;
                    switch (_selectedFilter) {
                      case 'Audio':
                        return e.type == 'song';
                      case 'Video':
                        return e.type == 'video';
                      case 'Literature':
                        return e.type == 'literature';
                      case 'Images':
                        return e.type == 'image';
                      default:
                        return true;
                    }
                  }).toList();

                  Widget offlineOrEmpty() => filteredOffline.isNotEmpty
                      ? _OfflineDownloadsList(items: filteredOffline)
                      : const _EmptyState();

                  return downloadsState.when(
                    initial: () => _offlineLoaded
                        ? offlineOrEmpty()
                        : const _LoadingState(),
                    loading: () => filteredOffline.isNotEmpty
                        ? _OfflineDownloadsList(items: filteredOffline)
                        : const _LoadingState(),
                    loaded: (downloads) => _DownloadsList(
                      downloads: downloads,
                      selectedFilter: _selectedFilter,
                      searchQuery: _searchController.text,
                    ),
                    error: (_) => offlineOrEmpty(),
                  );
                }),
              ),
            ],
          ),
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
            if (postType != 'image' && postType != 'post') return false;
            break;
        }
      }

      // Filter by search query
      if (searchQuery.isNotEmpty) {
        return item.transactable.title
            .toLowerCase()
            .contains(searchQuery.toLowerCase());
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
        return _DownloadItemCard(
          key: ValueKey(item.id),
          item: item,
        );
      },
    );
  }
}

class _DownloadItemCard extends ConsumerStatefulWidget {
  final DownloadItem item;

  const _DownloadItemCard({super.key, required this.item});

  @override
  ConsumerState<_DownloadItemCard> createState() => _DownloadItemCardState();
}

class _DownloadItemCardState extends ConsumerState<_DownloadItemCard> {
  late Future<Item?> _dbItemFuture;

  @override
  void initState() {
    super.initState();
    // Cache the future so it is created exactly ONCE per card lifetime,
    // not re-created on every build() call.
    _dbItemFuture =
        ref.read(itemsDaoProvider).getItemById(widget.item.id.toString());
  }

  @override
  void didUpdateWidget(_DownloadItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _dbItemFuture =
          ref.read(itemsDaoProvider).getItemById(widget.item.id.toString());
    }
  }

  String _extFromUrl(String url) {
    try {
      final path = Uri.parse(url).path.toLowerCase();
      const allowed = ['.jpg', '.jpeg', '.png', '.webp', '.gif'];
      for (final ext in allowed) {
        if (path.endsWith(ext)) return ext;
      }
    } catch (_) {}
    return '.jpg';
  }

  String _friendlyDownloadError(Object e) {
    // Handle DioException by type first — precise and doesn't rely on string matching.
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionError:
          return 'No internet connection';
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'Download timed out';
        case DioExceptionType.badResponse:
          final code = e.response?.statusCode;
          if (code == 401 || code == 403) return 'Login expired';
          if (code == 404) return 'File unavailable';
          if (code != null && code >= 500) return 'Server error ($code)';
          return 'Download failed';
        case DioExceptionType.cancel:
          return 'Download cancelled';
        default:
          break;
      }
    }

    final msg = e.toString().toLowerCase();
    if (msg.contains('failed host lookup') ||
        msg.contains('socketexception') ||
        msg.contains('connection')) {
      return 'No internet connection';
    }
    if (msg.contains('timeout')) return 'Download timed out';
    if (msg.contains('401') || msg.contains('403')) return 'Login expired';
    if (msg.contains('404')) return 'File unavailable';
    return 'Download failed';
  }

  IconData _getTypeIcon(String postType) {
    switch (postType.toLowerCase()) {
      case 'audio':
        return Icons.audiotrack;
      case 'video':
        return Icons.videocam;
      case 'literature':
        return Icons.menu_book;
      case 'image':
      case 'post':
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
      case 'post':
        return 'Image';
      case 'literature':
        return 'Document';
      default:
        return 'Media Content';
    }
  }

  String _getBadgeText(String postType) {
    switch (postType.toLowerCase()) {
      case 'post':
      case 'image':
        return 'IMAGE';
      case 'video':
        return 'VIDEO';
      case 'audio':
        return 'AUDIO';
      case 'literature':
        return 'LITERATURE';
      default:
        return postType.toUpperCase();
    }
  }

  Color _getTypeColor(String postType) {
    switch (postType.toLowerCase()) {
      case 'audio':
        return Colors.blue;
      case 'video':
        return Colors.red;
      case 'literature':
        return Colors.orange;
      case 'image':
      case 'post':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _buildActionButton(
      BuildContext context, WidgetRef ref, DownloadItem item) {
    final itemId = item.id.toString();
    final downloadProgress = ref.watch(downloadProgressProvider)[itemId];

    return FutureBuilder<Item?>(
      // Use the future cached in initState — never create a new DB call here.
      future: _dbItemFuture,
      builder: (context, snapshot) {
        final dbItem = snapshot.data;
        final isDownloaded =
            dbItem != null && dbItem.status == ItemStatus.downloaded.name;
        final isDownloading =
            dbItem != null && dbItem.status == ItemStatus.downloading.name;
        final hasError =
            downloadProgress != null && downloadProgress.error != null;
        // If download is in progress (either from progress provider or database), show progress indicator
        if ((downloadProgress != null && downloadProgress.isDownloading) ||
            isDownloading) {
          final progress = downloadProgress?.progress ?? 0.0;
          return Container(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  // value: progress,
                  value: progress > 0 ? progress : null,
                  strokeWidth: 3,
                  valueColor:
                  AlwaysStoppedAnimation<Color>(AppTheme.accentPink),
                  backgroundColor: Colors.white.withOpacity(0.3),
                ),
                Text(
                  '${(progress * 100).toInt()}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }

        // If item is downloaded (check database status first, then progress provider), show play/view icon
        if (isDownloaded ||
            (downloadProgress != null && downloadProgress.isCompleted)) {
          return IconButton(
            icon: Icon(
              _getActionIcon(item.transactable.postType),
              color: AppTheme.accentPink,
            ),
            onPressed: () => _handlePlayOrView(context, item),
          );
        }
        if (hasError) {
          return Tooltip(
            message: downloadProgress.error!,
            child: IconButton(
              icon: const Icon(
                Icons.download,
                color: AppTheme.accentPink,
              ),
              onPressed: () => _startDownload(context, ref, item),
            ),
          );
        }
        // Default state: show download icon
        return IconButton(
          icon: const Icon(
            Icons.download,
            color: AppTheme.accentPink,
          ),
          onPressed: () => _startDownload(context, ref, item),
        );
      },
    );
  }

  IconData _getActionIcon(String postType) {
    switch (postType.toLowerCase()) {
      case 'audio':
      case 'video':
        return Icons.play_arrow;
      case 'image':
      case 'post':
        return Icons.visibility;
      case 'literature':
        return Icons.menu_book;
      default:
        return Icons.play_arrow;
    }
  }

  manifest_models.DownloadType _mapPostTypeToDownloadType(String postType) {
    switch (postType.toLowerCase()) {
      case 'audio':
      case 'song':
        return manifest_models.DownloadType.song;
      case 'video':
        return manifest_models.DownloadType.video;
      case 'image':
      case 'post':
        return manifest_models.DownloadType.image;
      case 'literature':
        return manifest_models.DownloadType.literature;
      default:
        return manifest_models.DownloadType.image;
    }
  }

  // In PlayerScreen, replace _startDownload with the full flow from LibraryScreen
  Future<void> _startDownload(
      BuildContext context, WidgetRef ref, DownloadItem item) async {
    final itemId = item.id.toString();

    ref.read(downloadProgressProvider.notifier).startDownload(itemId);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Downloading ${item.transactable.title}')),
    );

    final itemsDao = ref.read(itemsDaoProvider);

    // Create or update DB entry
    var dbItem = await itemsDao.getItemById(itemId);
    if (dbItem == null) {
      await itemsDao.upsertItem(LocalItem(
        id: itemId,
        type: _mapPostTypeToDownloadType(item.transactable.postType),
        title: item.transactable.title,
        artist: null,
        coverUrl: item.transactable.imageUrl,
        version: 1,
        bytes: 0,
        checksumSha256: '',
        purchasedAt: null,
        status: ItemStatus.downloading,
        localPath: null,
        cipherNonce: null,
        lastUpdated: DateTime.now().toIso8601String(),
      ));
    } else {
      await itemsDao.updateItemStatus(itemId, ItemStatus.downloading);
    }

    try {
      String? url;

      switch (item.transactable.postType.toLowerCase()) {
        case 'audio':
        case 'video':
        case 'literature':
          url = item.transactable.fileUrl;
          break;

        default:
          url = item.transactable.imageUrl;
      }
      if (url == null || url.isEmpty) {
        throw Exception(
          item.transactable.postType.toLowerCase() == 'video'
              ? 'Video URL is missing for this item.'
              : 'No URL',
        );
      }

      // Resolve relative URLs to absolute
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        const base = 'https://openzippers.com';
        url = url.startsWith('/') ? '$base$url' : '$base/$url';
      }

      final isVideo = item.transactable.postType.toLowerCase() == 'video';
      final authToken = await SecureStorageService.getAuthToken();
      if (authToken == null) throw Exception('No auth token');

      final isS3Url = url.contains('amazonaws.com') || url.contains('X-Amz-');
      final dio = Dio(BaseOptions(
        // Videos can be large; allow more time for connect/receive.
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout:
        isVideo ? const Duration(minutes: 15) : const Duration(minutes: 5),
        sendTimeout: const Duration(seconds: 30),
        headers: {
          if (!isS3Url) 'Authorization': 'Bearer $authToken',
        },
      ));
      final response = await dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
        onReceiveProgress: (received, total) {
          if (total > 0) {
            ref
                .read(downloadProgressProvider.notifier)
                .updateProgress(itemId, (received / total).clamp(0.0, 0.99));
          }
        },
      );

      if (response.data == null || response.data!.isEmpty) {
        throw Exception('Empty file');
      }

      final responseBytes = Uint8List.fromList(response.data!);
      final userKey = await CryptoService.getUserKey(authToken);
      final encryptedData =
      await CryptoService.encrypt(responseBytes, userKey);

      final docs = await getApplicationDocumentsDirectory();
      final encDir = Directory('${docs.path}/encrypted');
      if (!await encDir.exists()) {
        await encDir.create(recursive: true);
      }

      final macBytes = encryptedData.mac.bytes;
      final fileDataWithMac = Uint8List(
        encryptedData.cipherText.length + macBytes.length,
      );

      fileDataWithMac.setRange(
        0,
        encryptedData.cipherText.length,
        encryptedData.cipherText,
      );

      fileDataWithMac.setRange(
        encryptedData.cipherText.length,
        fileDataWithMac.length,
        macBytes,
      );

      final encFile = File('${encDir.path}/$itemId.enc');
      await encFile.writeAsBytes(fileDataWithMac, flush: true);

      // Best-effort: cache the cover image locally so it shows up offline.
      // Failures here must NOT abort the download.
      // Default to null so _buildOfflineThumb shows the clean fallback icon
      // if the cover download fails, rather than storing a remote URL that
      // only works online (which caused the music-note fallback in the library).
      String? localCoverUrl;
      try {
        final rawCoverUrl = item.transactable.imageUrl;
        if (rawCoverUrl != null && rawCoverUrl.isNotEmpty) {
          final coversDir = Directory('${docs.path}/covers');
          if (!await coversDir.exists()) {
            await coversDir.create(recursive: true);
          }
          final ext = _extFromUrl(rawCoverUrl);
          final coverFile = File('${coversDir.path}/$itemId$ext');

          // Re-use an already-cached cover so we don't re-download on every
          // download attempt (e.g. retry after failure).
          if (await coverFile.exists() && await coverFile.length() > 0) {
            localCoverUrl = coverFile.path;
          } else {
            // Use the same proxy helper the rest of the app uses so CDN/auth
            // headers are applied consistently.
            final proxyUrl = ImageService.getWorkingProxyUrl(rawCoverUrl);
            final coverResp = await Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 15),
            )).get<List<int>>(
              proxyUrl,
              options: Options(
                responseType: ResponseType.bytes,
                headers: {
                  'User-Agent': 'OZ-Vault-App/1.0',
                  'Accept': 'image/*',
                },
              ),
            );
            if (coverResp.data != null && coverResp.data!.isNotEmpty) {
              final coverBytes = Uint8List.fromList(coverResp.data!);
              await coverFile.writeAsBytes(coverBytes, flush: true);
              localCoverUrl = coverFile.path;
            }
          }
        }
      } catch (e) {
        debugPrint('Cover cache failed for $itemId: $e');
        // localCoverUrl stays null → clean music-note fallback in library.
      }

      await itemsDao.updateItemLocalData(
        itemId,
        encFile.path,
        encryptedData.nonce,
      );

      await itemsDao.upsertItem(
        LocalItem(
          id: itemId,
          type: _mapPostTypeToDownloadType(item.transactable.postType),
          title: item.transactable.title,
          artist: item.transactable.title ?? '',
          coverUrl: localCoverUrl,
          version: 1,
          bytes: responseBytes.length,
          checksumSha256: '',
          purchasedAt: null,
          status: ItemStatus.downloaded,
          localPath: encFile.path,
          cipherNonce: encryptedData.nonce,
          lastUpdated: DateTime.now().toIso8601String(),
        ),
      );

      ref.read(downloadProgressProvider.notifier).completeDownload(itemId);

      // Refresh the cached DB future so the action button flips to "play"
      // without requiring a full hot restart.
      if (mounted) {
        setState(() {
          _dbItemFuture = ref.read(itemsDaoProvider).getItemById(itemId);
        });
      }
    } catch (e) {
      // Catch Object broadly so DioException / SocketException / any Error
      // subclass is always handled and never escapes to the Flutter error zone
      // (unhandled async void exception = app crash on failed host lookup).
      debugPrint('[Download] failed: $e');
      try {
        await itemsDao.updateItemStatus(itemId, ItemStatus.failed);
      } catch (_) {}
      ref.read(downloadProgressProvider.notifier).failDownload(
        itemId,
        _friendlyDownloadError(e),
      );
    }
  }

  Future<void> _simulateDownloadProgress(
      WidgetRef ref, String itemId, DownloadItem downloadItem) async {
    final itemsDao = ref.read(itemsDaoProvider);

    // Check if item exists in database, if not create it
    var dbItem = await itemsDao.getItemById(itemId);
    if (dbItem == null) {
      // Create item in database from DownloadItem
      // Map DownloadItem (from API) to LocalItem
      final transactable = downloadItem.transactable;
      final localItem = LocalItem(
        id: itemId,
        type: _mapPostTypeToDownloadType(transactable.postType),
        title: transactable.title,
        artist: null,
        coverUrl: transactable.imageUrl,
        version: 1,
        // Default version
        bytes: 0,
        // Will be updated when file is downloaded
        checksumSha256: '',
        // Will be updated when file is downloaded
        purchasedAt: null,
        status: ItemStatus.downloading,
        localPath: null,
        cipherNonce: null,
        lastUpdated: DateTime.now().toIso8601String(),
      );
      await itemsDao.upsertItem(localItem);
      dbItem = await itemsDao.getItemById(itemId);
    } else {
      // Update existing item status to downloading
      await itemsDao.updateItemStatus(itemId, ItemStatus.downloading);
    }

    // Simulate download progress for demo purposes
    for (int i = 0; i <= 100; i += 10) {
      await Future.delayed(const Duration(milliseconds: 200));
      ref
          .read(downloadProgressProvider.notifier)
          .updateProgress(itemId, i / 100.0);
    }

    // Download and encrypt the file BEFORE marking as complete
    try {
      // Try to find the item in current downloads list to get a URL
      final downloadsState = ref.read(downloadsNotifierProvider);
      String? url;
      downloadsState.maybeWhen(
        loaded: (downloads) {
          final matches = downloads.where((d) => d.id.toString() == itemId);
          if (matches.isNotEmpty) {
            final found = matches.first;
            url = found.transactable.fileUrl ?? found.transactable.imageUrl;
          }
        },
        orElse: () {},
      );

      if (url != null && url!.isNotEmpty) {
        // Resolve relative URLs to absolute
        if (!url!.startsWith('http://') && !url!.startsWith('https://')) {
          const base = 'https://openzippers.com';
          url = url!.startsWith('/') ? '$base$url' : '$base/$url';
        }

        final authToken = await SecureStorageService.getAuthToken();
        final isS3Url = url!.contains('amazonaws.com') || url!.contains('X-Amz-');
        final dio = Dio();
        final response = await dio.get<List<int>>(
          url!,
          options: Options(
            responseType: ResponseType.bytes,
            headers: {
              if (authToken != null && !isS3Url) 'Authorization': 'Bearer $authToken',
            },
          ),
          onReceiveProgress: (received, total) {
            if (total > 0) {
              ref
                  .read(downloadProgressProvider.notifier)
                  .updateProgress(itemId, (received / total).clamp(0.0, 0.99));
            }
          },
        );
        if (response.data != null && response.data!.isNotEmpty) {
          final fileData = Uint8List.fromList(response.data!);

          if (authToken != null) {
            // Get user key
            final userKey = await CryptoService.getUserKey(authToken);

            // Encrypt file data
            final encryptedData =
            await CryptoService.encrypt(fileData, userKey);

            // Save encrypted file with MAC appended
            final docs = await getApplicationDocumentsDirectory();
            final encDir = Directory('${docs.path}/encrypted');
            if (!await encDir.exists()) {
              await encDir.create(recursive: true);
            }
            final encryptedFile = File('${encDir.path}/$itemId.enc');

            // Append MAC to cipherText for storage (MAC is 16 bytes for AES-GCM-256)
            final macBytes = encryptedData.mac.bytes;
            final fileDataWithMac =
            Uint8List(encryptedData.cipherText.length + macBytes.length);
            fileDataWithMac.setRange(
                0, encryptedData.cipherText.length, encryptedData.cipherText);
            fileDataWithMac.setRange(encryptedData.cipherText.length,
                fileDataWithMac.length, macBytes);

            await encryptedFile.writeAsBytes(fileDataWithMac, flush: true);

            // Update database with encrypted file info (localPath and cipherNonce)
            await itemsDao.updateItemLocalData(
              itemId,
              encryptedFile.path,
              encryptedData.nonce,
            );
          } else {
            // If no auth token, we can't encrypt properly, so don't mark as downloaded
            // This should not happen in production, but handle gracefully
            print('Warning: No auth token available for encryption');
            await itemsDao.updateItemStatus(itemId, ItemStatus.failed);
            ref
                .read(downloadProgressProvider.notifier)
                .failDownload(itemId, 'No auth token');
            return;
          }

          // Mark as completed in progress provider and database AFTER file is saved
          ref.read(downloadProgressProvider.notifier).completeDownload(itemId);
          await itemsDao.updateItemStatus(itemId, ItemStatus.downloaded);
        } else {
          // No file data, mark as failed
          await itemsDao.updateItemStatus(itemId, ItemStatus.failed);
          ref
              .read(downloadProgressProvider.notifier)
              .failDownload(itemId, 'No file data received');
        }
      } else {
        // No URL available, mark as failed
        await itemsDao.updateItemStatus(itemId, ItemStatus.failed);
        ref
            .read(downloadProgressProvider.notifier)
            .failDownload(itemId, 'No download URL available');
      }
    } catch (e) {
      print('Error downloading/encrypting file: $e');

      await itemsDao.updateItemStatus(itemId, ItemStatus.failed);

      ref.read(downloadProgressProvider.notifier).failDownload(
        itemId,
        _friendlyDownloadError(e),
      );
    }
  }

  void _handlePlayOrView(BuildContext context, DownloadItem item) {
    final postType = item.transactable.postType.toLowerCase();
    final itemId = item.id.toString();
    final titleQ = 'title=' + Uri.encodeComponent(item.transactable.title);

    // No longer pass URL parameters - only play from local files
    switch (postType) {
      case 'audio':
        context.push('/audio-player/$itemId?$titleQ');
        break;
      case 'video':
        context.push('/video-player/$itemId?$titleQ');
        break;
      case 'image':
      case 'post':
      // For images, we still need URL for viewing
        final url = item.transactable.imageUrl ?? item.transactable.fileUrl;
        final urlQ = (url != null && url.isNotEmpty)
            ? '&url=${Uri.encodeComponent(url)}'
            : '';
        context.push('/image-viewer/$itemId?$titleQ$urlQ');
        break;
      case 'literature':
      // For PDFs, we still need URL for viewing
        final url = item.transactable.fileUrl;
        final urlQ = (url != null && url.isNotEmpty)
            ? '&url=${Uri.encodeComponent(url)}'
            : '';
        context.push('/pdf-viewer/$itemId?$titleQ$urlQ');
        break;
      default:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Opening: ${item.transactable.title}'),
            backgroundColor: AppTheme.accentPink,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white.withOpacity(0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _handlePlayOrView(context, item),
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
                  color: _getTypeColor(item.transactable.postType)
                      .withOpacity(0.2),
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
                          imageUrl: ImageService.getWorkingProxyUrl(
                              item.transactable.imageUrl!),
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          httpHeaders: {
                            'User-Agent': 'OZ-Vault-App/1.0',
                            'Accept': 'image/*',
                          },
                          placeholder: (context, url) =>
                          const SizedBox.shrink(),
                          errorWidget: (context, url, error) =>
                          const SizedBox.shrink(),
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
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _getTypeColor(item.transactable.postType)
                                .withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _getBadgeText(item.transactable.postType),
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
              _buildActionButton(context, ref, item),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineDownloadsList extends StatelessWidget {
  final List<Item> items;

  const _OfflineDownloadsList({
    required this.items,
  });

  Widget _buildOfflineThumb(String? coverUrl) {
    const fallback = Icon(
      Icons.music_note,
      color: Colors.white,
      size: 32,
    );

    if (coverUrl == null || coverUrl.isEmpty) {
      return fallback;
    }

    final file = File(coverUrl);

    if (!file.existsSync()) {
      return fallback;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        file,
        width: 60,
        height: 60,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'No offline downloads',
          style: TextStyle(color: Colors.white),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: Colors.white.withOpacity(0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              final type = item.type;
              final cover = item.coverUrl ?? '';
              final isLocalCover =
                  cover.isNotEmpty && !cover.startsWith('http');
              final coverParam = isLocalCover
                  ? '&localCover=${Uri.encodeComponent(cover)}'
                  : '&cover=${Uri.encodeComponent(cover)}';

              if (type == 'song') {
                context.push(
                  '/audio-player/${item.id}'
                      '?offline=true'
                      '&title=${Uri.encodeComponent(item.title)}'
                      '$coverParam',
                );
              } else if (type == 'video') {
                context.push(
                  '/video-player/${item.id}'
                      '?offline=true'
                      '&title=${Uri.encodeComponent(item.title)}'
                      '$coverParam',
                );
              }
            },
            child: ListTile(
              leading: _buildOfflineThumb(item.coverUrl),
              title: Text(
                item.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                item.artist ?? 'Offline media',
                style: TextStyle(
                  color: Colors.white70,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
