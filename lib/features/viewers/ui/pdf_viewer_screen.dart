import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'dart:html' as html;
import 'package:flutter/foundation.dart';
import '../data/services/pdf_viewer_service.dart';
import '../../downloads/data/services/download_manager.dart';
import '../../downloads/data/database/database.dart';
import '../../manifest/data/repository/manifest_repository.dart';
import '../../downloads/data/models/local_item.dart';
import '../../../../core/logging/logger.dart';

// TODO: Fix undefined providers
// final pdfViewerServiceProvider = Provider<PdfViewerService>((ref) {
//   final downloadManager = ref.watch(downloadManagerProvider);
//   final cryptoService = ref.watch(cryptoServiceProvider);
//   return PdfViewerService(downloadManager, cryptoService);
// });

class PdfViewerScreen extends ConsumerStatefulWidget {
  final String itemId;
  const PdfViewerScreen({super.key, required this.itemId});

  @override
  ConsumerState<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends ConsumerState<PdfViewerScreen> {
  LocalItem? _item;
  PdfViewerService? _pdfViewerService;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializePdfViewer();
  }

  Future<void> _initializePdfViewer() async {
    // TODO: Fix undefined providers
    // _pdfViewerService = ref.read(pdfViewerServiceProvider);
    // final manifestRepository = ref.read(manifestRepositoryProvider);
    // _item = await manifestRepository.getLocalItemById(widget.itemId);

    // TODO: Fix when providers are available
    setState(() {
      _isLoading = false;
    });
    // if (_item != null) {
    //   setState(() {
    //     _isLoading = false;
    //   });
    // } else {
    //   Logger.error('PDF item not found: ${widget.itemId}');
    //   if (mounted) {
    //     context.pop();
    //   }
    // }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loading PDF')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_item == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: const Center(child: Text('Failed to load PDF.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_item!.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            onPressed: () {
              // For web, open PDF in new tab
              if (kIsWeb) {
                // TODO: Fix undefined streamUrl getter
                // final url = _item!.streamUrl ?? 'about:blank';
                final url = 'about:blank';
                html.window.open(url, '_blank');
              }
            },
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.picture_as_pdf,
              size: 100,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              _item!.title,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'PDF Viewer',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Open in Browser'),
              onPressed: () {
                if (kIsWeb) {
                  // TODO: Fix undefined streamUrl getter
                // final url = _item!.streamUrl ?? 'about:blank';
                final url = 'about:blank';
                  html.window.open(url, '_blank');
                }
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Note: PDF viewing is not fully implemented for web.\nUse the "Open in Browser" button to view the PDF.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}