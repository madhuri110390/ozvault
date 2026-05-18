import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/logging/logger.dart';

// TODO: Fix undefined providers
// final pdfViewerServiceProvider = Provider<PdfViewerService>((ref) {
//   final downloadManager = ref.watch(downloadManagerProvider);
//   final cryptoService = ref.watch(cryptoServiceProvider);
//   return PdfViewerService(downloadManager, cryptoService);
// });

class PdfViewerScreen extends ConsumerStatefulWidget {
  final String itemId;
  final String? pdfUrl; // optional direct URL fallback
  final String? displayTitle;
  const PdfViewerScreen({super.key, required this.itemId, this.pdfUrl, this.displayTitle});

  @override
  ConsumerState<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends ConsumerState<PdfViewerScreen> {
  bool _isLoading = true;
  String? _localPath;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializePdfViewer();
  }

  Future<void> _initializePdfViewer() async {
    try {
      if (widget.pdfUrl == null || widget.pdfUrl!.isEmpty) {
        throw Exception('No PDF URL provided');
      }
      final tempDir = await getTemporaryDirectory();
      final savePath = '${tempDir.path}/oz_pdf_${widget.itemId}.pdf';
      await Dio().download(widget.pdfUrl!, savePath);
      if (mounted) {
        setState(() {
          _localPath = savePath;
          _isLoading = false;
        });
      }
    } catch (e) {
      Logger.error('PDF load error', e);
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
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
        title: Text(widget.displayTitle ?? 'PDF'),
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
      ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Colors.white))
            : (_error != null)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                    ),
                  )
                : _localPath == null
                    ? const Center(child: Text('No PDF to display', style: TextStyle(color: Colors.white)))
                    : PDFView(
                        filePath: _localPath!,
                        enableSwipe: true,
                        swipeHorizontal: true,
                        nightMode: true,
                      ),
      ),
    );
  }
}