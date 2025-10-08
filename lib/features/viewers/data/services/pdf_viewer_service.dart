import 'dart:io';
import 'dart:typed_data';
import '../../../downloads/data/models/local_item.dart';
import '../../../downloads/data/services/download_manager.dart';
import '../../../../core/logging/logger.dart';

class PdfViewerService {
  final DownloadManager _downloadManager;
  
  PdfViewerService(DownloadManager downloadManager)
      : _downloadManager = downloadManager;
  
  Future<Uint8List> getPdfData(LocalItem item) async {
    try {
      Logger.info('Loading PDF data for item: ${item.title}');
      
      if (item.status == ItemStatus.downloaded) {
        // Decrypt local file
        return await _downloadManager.decryptItem(item.id);
      // TODO: Fix undefined streamUrl getter
      // } else if (item.streamUrl != null) {
        // For now, we can't stream PDFs directly
        // In a real implementation, you might want to download and cache
        throw PdfViewerException('PDF not downloaded. Please download first.');
      } else {
        throw PdfViewerException('No PDF source available');
      }
    } catch (e) {
      Logger.error('Error loading PDF data for item: ${item.title}', e);
      rethrow;
    }
  }
  
  // Create a temporary file for the PDF (for native_pdf_view)
  Future<File> createTempPdfFile(LocalItem item) async {
    try {
      final pdfData = await getPdfData(item);
      
      // Create temp directory
      final tempDir = await Directory.systemTemp.createTemp('oz_vault_pdf_');
      final tempFile = File('${tempDir.path}/${item.id}.pdf');
      
      // Write PDF data to temp file
      await tempFile.writeAsBytes(pdfData);
      
      Logger.info('Created temp PDF file for item: ${item.title}');
      return tempFile;
    } catch (e) {
      Logger.error('Error creating temp PDF file for item: ${item.title}', e);
      rethrow;
    }
  }
  
  // Clean up temp file
  Future<void> cleanupTempFile(File tempFile) async {
    try {
      if (await tempFile.exists()) {
        await tempFile.delete();
        Logger.info('Cleaned up temp PDF file');
      }
    } catch (e) {
      Logger.error('Error cleaning up temp PDF file', e);
    }
  }
  
  // Get PDF page count (basic implementation)
  Future<int> getPageCount(LocalItem item) async {
    try {
      final pdfData = await getPdfData(item);
      // This is a simplified implementation
      // In a real app, you'd use a proper PDF library to get page count
      return 1; // Placeholder
    } catch (e) {
      Logger.error('Error getting PDF page count for item: ${item.title}', e);
      return 1;
    }
  }
}

class PdfViewerException implements Exception {
  final String message;
  
  const PdfViewerException(this.message);
  
  @override
  String toString() => 'PdfViewerException: $message';
}
