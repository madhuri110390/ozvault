import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_view/photo_view.dart';
import '../data/services/image_viewer_service.dart';
import '../../downloads/data/services/download_manager.dart';
import '../../downloads/data/database/database.dart';
import '../../manifest/data/repository/manifest_repository.dart';
import '../../manifest/domain/manifest_notifier.dart';
import '../../downloads/domain/downloads_notifier.dart';
import '../../downloads/data/models/local_item.dart';

class ImageViewerScreen extends ConsumerStatefulWidget {
  final String itemId;
  final String? imageUrl; // optional direct URL fallback
  final String? displayTitle;

  const ImageViewerScreen({super.key, required this.itemId, this.imageUrl, this.displayTitle});

  @override
  ConsumerState<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends ConsumerState<ImageViewerScreen> {
  ImageViewerService? _imageViewerService;
  LocalItem? _item;
  File? _tempFile;
  ImageProvider? _networkImage;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    try {
      // If a direct URL is provided, use it without DB/manifest dependency
      if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
        setState(() {
          _networkImage = NetworkImage(widget.imageUrl!);
          _isLoading = false;
        });
        return;
      }

      // Get item from database
      final itemsDao = ref.read(itemsDaoProvider);
      final manifestRepository = ref.read(manifestRepositoryProvider);
      final downloadManager = DownloadManager(itemsDao, manifestRepository);
      
      var item = await manifestRepository.getItemById(widget.itemId);
      // Fallback: force sync manifest once if item isn't in local DB
      if (item == null) {
        try {
          await manifestRepository.syncManifest(forceFullSync: true);
          item = await manifestRepository.getItemById(widget.itemId);
        } catch (_) {
          // ignore sync errors when offline; we'll surface a friendly message below
        }
      }
      if (item == null) {
        throw Exception('Item not found');
      }

      setState(() {
        _item = item;
      });

      // Initialize image viewer service
      _imageViewerService = ImageViewerService(downloadManager);
      
      // Create temp file for the image
      _tempFile = await _imageViewerService!.createTempImageFile(item);
      
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  @override
  void dispose() {
    if (_tempFile != null && _imageViewerService != null) {
      _imageViewerService!.cleanupTempFile(_tempFile!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go('/library');
        }
        return false; // Prevent default pop since we handled it
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black54,
        title: Text(widget.displayTitle ?? _item?.title ?? 'Image'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/library');
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showImageInfo(context),
          ),
        ],
      ),
      body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.white,
            ),
            const SizedBox(height: 16),
            Text(
              'Error loading image',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white70,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _isLoading = true;
                  _error = null;
                });
                _loadImage();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_networkImage != null) {
      return PhotoView(
        imageProvider: _networkImage!,
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 2.0,
        initialScale: PhotoViewComputedScale.contained,
        backgroundDecoration: const BoxDecoration(color: Colors.black),
        loadingBuilder: (context, event) => const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    if (_tempFile == null) {
      return const Center(
        child: Text(
          'No image file available',
          style: TextStyle(color: Colors.white),
        ),
      );
    }

    return PhotoView(
      imageProvider: FileImage(_tempFile!),
      minScale: PhotoViewComputedScale.contained,
      maxScale: PhotoViewComputedScale.covered * 2.0,
      initialScale: PhotoViewComputedScale.contained,
      backgroundDecoration: const BoxDecoration(color: Colors.black),
      loadingBuilder: (context, event) => const Center(
        child: CircularProgressIndicator(color: Colors.white),
      ),
      errorBuilder: (context, error, stackTrace) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.white,
            ),
            const SizedBox(height: 16),
            Text(
              'Error displaying image',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white70,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _showImageInfo(BuildContext context) {
    if (_item == null) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Image Information'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoRow('Title', _item!.title),
            if (_item!.artist != null) _buildInfoRow('Artist', _item!.artist!),
            _buildInfoRow('Type', _item!.type.name.toUpperCase()),
            _buildInfoRow('Size', _formatBytes(_item!.bytes)),
            _buildInfoRow('Status', _item!.status.name),
            if (_item!.purchasedAt != null)
              _buildInfoRow('Purchased', _formatDate(_item!.purchasedAt!)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: Text(value),
          ),
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return dateString;
    }
  }
}
