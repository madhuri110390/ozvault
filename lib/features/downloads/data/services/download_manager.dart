import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../models/local_item.dart';
import '../database/items_dao.dart';
import '../database/database.dart';
import '../../../manifest/data/repository/manifest_repository.dart';
import '../../../../core/crypto/crypto_service.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/logging/logger.dart';

// FIX: Removed `package:background_downloader/background_downloader.dart` —
// it was unused and its import triggers native-channel initialisation that
// can contribute to startup jank / ANR on slow devices.

// ---------------------------------------------------------------------------
// Isolate-safe top-level function for decryption.
// Must be top-level (not a closure) so Flutter's compute() can spawn it.
//
// RULES for code that runs inside compute():
//   - NO Logger calls          → Logger uses platform channels; unavailable in isolates.
//   - NO plugin/singleton refs → same reason.
//   - NO WidgetsBinding refs   → only available on the main isolate.
//   - Only pure Dart + pure-Dart packages (cryptography is pure Dart → OK).
// ---------------------------------------------------------------------------
Future<Uint8List> _decryptIsolate(Map<String, dynamic> args) async {
  final fileData   = args['fileData']   as Uint8List;
  final nonceBytes = args['nonce']      as Uint8List;
  final keyBytes   = args['keyBytes']   as Uint8List;

  const macLen = 16;

  // Sanity check: file must be larger than the 16-byte MAC.
  if (fileData.length <= macLen) {
    throw DownloadException(
      'Encrypted file is too small or corrupted. Please re-download this item.',
    );
  }

  final cipherText = Uint8List.sublistView(fileData, 0, fileData.length - macLen);
  final macBytes   = Uint8List.sublistView(fileData, fileData.length - macLen);

  final algorithm = AesGcm.with256bits();
  final secretKey = SecretKey(keyBytes);
  final secretBox = SecretBox(cipherText, nonce: nonceBytes, mac: Mac(macBytes));

  try {
    return Uint8List.fromList(
      await algorithm.decrypt(secretBox, secretKey: secretKey),
    );
  } on SecretBoxAuthenticationError {
    // MAC mismatch — key, nonce, or ciphertext is wrong / file is corrupted.
    //
    // NOTE: cryptography 2.x AES-GCM always verifies the MAC and provides
    // no API to skip it, so a "no-MAC legacy" fallback is not possible with
    // this package version. Users with old-format files must re-download.
    throw DownloadException(
      'File decryption failed: the downloaded file appears to be in an '
          'old or unsupported format. Please delete and re-download this item.',
    );
  }
}

class DownloadManager {
  final ItemsDao _itemsDao;
  final ManifestRepository _manifestRepository;

  DownloadManager(ItemsDao itemsDao, ManifestRepository manifestRepository)
      : _itemsDao = itemsDao,
        _manifestRepository = manifestRepository;

  // FIX: was throwing UnimplementedError — any call from the UI would produce
  // an unhandled exception / red-screen crash. Now returns a descriptive
  // DownloadException so callers can surface a proper error message.
  Future<void> downloadItem(String itemId) async {
    throw DownloadException(
      'Direct download is not yet implemented for item: $itemId',
    );
  }

  Future<void> _processDownloadedFile(
      String itemId,
      File tempFile,
      LocalItem manifestItem,
      ) async {
    try {
      Logger.info('Processing downloaded file for item: $itemId');

      final fileData = await tempFile.readAsBytes();

      if (!(await CryptoService.verifyChecksum(fileData, manifestItem.checksumSha256))) {
        await tempFile.delete();
        throw DownloadException('Checksum verification failed');
      }

      final authToken = await SecureStorageService.getAuthToken();
      if (authToken == null) {
        throw DownloadException('No auth token available for encryption');
      }

      final userKey       = await CryptoService.getUserKey(authToken);
      final encryptedData = await CryptoService.encrypt(fileData, userKey);

      final appDir      = await getApplicationDocumentsDirectory();
      final encryptedDir = Directory(p.join(appDir.path, 'encrypted'));
      if (!await encryptedDir.exists()) {
        await encryptedDir.create(recursive: true);
      }

      final encryptedFile = File(p.join(encryptedDir.path, '$itemId.enc'));

      final macBytes         = encryptedData.mac.bytes;
      final encryptedFileData =
      Uint8List(encryptedData.cipherText.length + macBytes.length);
      encryptedFileData.setRange(
          0, encryptedData.cipherText.length, encryptedData.cipherText);
      encryptedFileData.setRange(
          encryptedData.cipherText.length, encryptedFileData.length, macBytes);

      await encryptedFile.writeAsBytes(encryptedFileData);

      await _itemsDao.updateItemLocalData(
        itemId,
        encryptedFile.path,
        encryptedData.nonce,
      );

      await tempFile.delete();

      Logger.info('Successfully processed and encrypted file for item: $itemId');
    } catch (e) {
      Logger.error('Error processing downloaded file for item: $itemId', e);
      rethrow;
    }
  }

  /// Decrypts a downloaded item and returns the plaintext bytes.
  ///
  /// Key design decisions:
  ///   1. Key resolution checks secure-storage cache FIRST; only hits the
  ///      network when the key isn't cached → no DioException when offline.
  ///   2. AES-GCM decrypt runs in a background isolate via compute() →
  ///      main thread never blocks → no ANR / SIGQUIT on Android.
  Future<Uint8List> decryptItem(String itemId) async {
    try {
      Logger.info('Decrypting item: $itemId');

      // ── 1. Load item from DB ──────────────────────────────────────────────
      final item = await _itemsDao.getItemById(itemId);
      if (item == null) {
        throw DownloadException('Item not found: $itemId');
      }
      if (item.localPath == null || item.cipherNonce == null) {
        throw DownloadException(
            'Item not downloaded or missing encryption data');
      }

      // ── 2. Read encrypted bytes from disk ────────────────────────────────
      final encryptedFile = File(item.localPath!);
      if (!await encryptedFile.exists()) {
        throw DownloadException('Encrypted file not found');
      }
      final fileData = await encryptedFile.readAsBytes();

      // ── 3. Resolve decryption key — cache-first, no network fallback ──────
      final storedKey = await SecureStorageService.getUserKey();
      Uint8List keyBytes;

      if (storedKey != null && storedKey.isNotEmpty) {
        keyBytes = Uint8List.fromList(storedKey);
      } else {
        // Key not cached — need auth token to fetch it from the server.
        final authToken = await SecureStorageService.getAuthToken();
        if (authToken == null) {
          throw DownloadException('Not signed in — cannot decrypt item');
        }
        final userKey  = await CryptoService.getUserKey(authToken);
        final extracted = await userKey.extractBytes();
        keyBytes = Uint8List.fromList(extracted);

        // FIX: old unawaited() had no error handler — a saveUserKey failure
        // would produce an unhandled Future error and crash in debug mode.
        // Now we catch and log silently; caching is best-effort.
        unawaited(
          SecureStorageService.saveUserKey(keyBytes).catchError((Object e) {
            Logger.error('Failed to cache user key (non-fatal)', e);
          }),
        );
      }

      // ── 4. FIX: ensure nonce is Uint8List before crossing isolate boundary ─
      // If the DB layer returns List<int>, the `as Uint8List` cast inside the
      // isolate will throw a TypeError. Normalize here on the main isolate.
      final nonceBytes = item.cipherNonce is Uint8List
          ? item.cipherNonce! as Uint8List
          : Uint8List.fromList(item.cipherNonce!);

      // ── 5. Decrypt in a background isolate ───────────────────────────────
      // compute() spawns a Dart isolate; the main thread stays free →
      // no ANR on Android, no dropped frames on iOS.
      final decryptedData = await compute<Map<String, dynamic>, Uint8List>(
        _decryptIsolate,
        {
          'fileData': fileData,
          'nonce':    nonceBytes,
          'keyBytes': keyBytes,
        },
      );

      Logger.info('Successfully decrypted item: $itemId');
      return decryptedData;
    } on DownloadException {
      rethrow; // already formatted — don't double-wrap
    } catch (e) {
      Logger.error('Error decrypting item: $itemId', e);
      rethrow;
    }
  }

  Future<void> deleteItem(String itemId) async {
    try {
      Logger.info('Deleting item: $itemId');

      final item = await _itemsDao.getItemById(itemId);
      if (item == null) throw DownloadException('Item not found: $itemId');

      if (item.localPath != null) {
        final encryptedFile = File(item.localPath!);
        if (await encryptedFile.exists()) {
          await encryptedFile.delete();
        }
      }

      await _itemsDao.deleteItem(itemId);
      Logger.info('Successfully deleted item: $itemId');
    } catch (e) {
      Logger.error('Error deleting item: $itemId', e);
      rethrow;
    }
  }

  Future<void> clearAllDownloads() async {
    try {
      Logger.info('Clearing all downloads');

      final downloadedItems = await _itemsDao.getDownloadedItems();
      for (final item in downloadedItems) {
        if (item.localPath != null) {
          final encryptedFile = File(item.localPath!);
          if (await encryptedFile.exists()) {
            await encryptedFile.delete();
          }
        }
      }

      await _itemsDao.deleteAllItems();
      Logger.info('Successfully cleared all downloads');
    } catch (e) {
      Logger.error('Error clearing all downloads', e);
      rethrow;
    }
  }

  Future<DownloadProgress?> getDownloadProgress(String itemId) async {
    try {
      return null;
    } catch (e) {
      Logger.error(
          'Error getting download progress for item: $itemId', e);
      return null;
    }
  }
}

class DownloadException implements Exception {
  final String message;
  const DownloadException(this.message);

  @override
  String toString() => 'DownloadException: $message';
}

class DownloadProgress {
  final double progress;
  final int bytesDownloaded;
  final int totalBytes;
  final double speed;

  const DownloadProgress({
    required this.progress,
    required this.bytesDownloaded,
    required this.totalBytes,
    required this.speed,
  });
}