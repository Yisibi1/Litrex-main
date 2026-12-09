import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import '../main.dart';
import '../model/OfflineBookModel.dart';
import '../model/DashboardResponse.dart';
import '../utils/Extensions/string_extensions.dart';

/// Pure top-level AES-CBC encryption helper (safe to run inside Isolate.run).
/// Disk format is 100% identical to legacy format: [16-byte IV][AES-CBC PKCS7 ciphertext].
/// Uses pure `Uint8List` (zero boxed `List<int>` allocation / zero DRT_AllocateArray spikes).
Uint8List encryptBytesPure(Uint8List plainBytes, Uint8List keyBytes, {Uint8List? fixedIvBytes}) {
  final key = encrypt.Key(keyBytes);
  final iv = fixedIvBytes != null ? encrypt.IV(fixedIvBytes) : encrypt.IV.fromSecureRandom(16);
  final encrypter = encrypt.Encrypter(encrypt.AES(key));
  final encrypted = encrypter.encryptBytes(plainBytes, iv: iv);
  final cipherBytes = encrypted.bytes;

  final combined = Uint8List(iv.bytes.length + cipherBytes.length);
  combined.setRange(0, iv.bytes.length, iv.bytes);
  combined.setRange(iv.bytes.length, combined.length, cipherBytes);
  return combined;
}

/// Pure top-level AES-CBC decryption helper (safe to run inside Isolate.run).
/// Returns `Uint8List` directly without intermediate `List<int>` concatenation.
Uint8List decryptBytesPure(Uint8List combinedBytes, Uint8List keyBytes) {
  if (combinedBytes.length <= 16) {
    throw const FormatException('Encrypted payload too short');
  }
  final ivBytes = Uint8List.sublistView(combinedBytes, 0, 16);
  final cipherBytes = Uint8List.sublistView(combinedBytes, 16);

  final key = encrypt.Key(keyBytes);
  final iv = encrypt.IV(ivBytes);
  final encrypter = encrypt.Encrypter(encrypt.AES(key));
  final decrypted = encrypter.decryptBytes(encrypt.Encrypted(cipherBytes), iv: iv);
  return decrypted is Uint8List ? decrypted : Uint8List.fromList(decrypted);
}

void _encryptFileIsolate(String rawPath, String encPath, Uint8List keyBytes) {
  final rawBytes = File(rawPath).readAsBytesSync();
  final combined = encryptBytesPure(rawBytes, keyBytes);
  File(encPath).writeAsBytesSync(combined, flush: true);
}

void _decryptFileIsolate(String encPath, String outPdfPath, Uint8List keyBytes) {
  final combined = File(encPath).readAsBytesSync();
  final plainBytes = decryptBytesPure(combined, keyBytes);
  File(outPdfPath).writeAsBytesSync(plainBytes, flush: true);
}

Uint8List _decryptBytesFromFileIsolate(String encPath, Uint8List keyBytes) {
  final combined = File(encPath).readAsBytesSync();
  return decryptBytesPure(combined, keyBytes);
}

Future<void> _runEncryptFileIsolate(String rawPath, String encPath, Uint8List keyBytes) {
  return Isolate.run(() => _encryptFileIsolate(rawPath, encPath, keyBytes));
}

Future<void> _runDecryptFileIsolate(String encPath, String outPdfPath, Uint8List keyBytes) {
  return Isolate.run(() => _decryptFileIsolate(encPath, outPdfPath, keyBytes));
}

Future<Uint8List> _runDecryptBytesFromFileIsolate(String encPath, Uint8List keyBytes) {
  return Isolate.run(() => _decryptBytesFromFileIsolate(encPath, keyBytes));
}

class OfflineReadingService {
  static final OfflineReadingService _instance = OfflineReadingService._internal();

  factory OfflineReadingService() {
    return _instance;
  }

  OfflineReadingService._internal();

  final _storage = const FlutterSecureStorage();
  final _dio = Dio();
  static const _keyStorageKey = 'offline_book_key';
  static const _booksPrefsKey = 'offline_books_list';
  static const _tempDecryptedPrefix = 'litrex_dec_';

  Uint8List? _cachedKeyBytes;

  // Initialize/Get Encryption Key (cached in memory after first read)
  Future<Uint8List> _getOrGenerateKeyBytes() async {
    if (_cachedKeyBytes != null) return _cachedKeyBytes!;
    final String? keyString = await _storage.read(key: _keyStorageKey);
    if (keyString == null) {
      final key = encrypt.Key.fromSecureRandom(32);
      await _storage.write(key: _keyStorageKey, value: base64UrlEncode(key.bytes));
      _cachedKeyBytes = key.bytes;
      return key.bytes;
    } else {
      final decoded = Uint8List.fromList(base64Url.decode(keyString));
      _cachedKeyBytes = decoded;
      return decoded;
    }
  }

  // Get list of downloaded books
  Future<List<OfflineBook>> getDownloadedBooks() async {
    final String? booksJson = sharedPreferences.getString(_booksPrefsKey);
    if (booksJson == null || booksJson.isEmpty) return [];

    final List<dynamic> list = jsonDecode(booksJson);
    return list.map((e) => OfflineBook.fromJson(e)).toList();
  }

  // Check if book is downloaded
  Future<bool> isBookDownloaded(String bookId) async {
    final books = await getDownloadedBooks();
    return books.any((b) => b.id == bookId);
  }

  // Download directly to temp file and encrypt in a background Isolate (zero UI thread freeze)
  Future<void> downloadBook(Book bookData, String fileUrl, {Function(int, int)? onReceiveProgress}) async {
    final bookId = bookData.id!;
    File? rawTempFile;
    try {
      final tempDir = await getTemporaryDirectory();
      final rawPath = '${tempDir.path}/litrex_dl_${bookId}_${DateTime.now().millisecondsSinceEpoch}.tmp';
      rawTempFile = File(rawPath);

      // 1. Stream download straight to disk (avoids holding full PDF in Dart heap)
      await _dio.download(
        fileUrl,
        rawPath,
        onReceiveProgress: onReceiveProgress,
      );

      // 2. Encrypt inside a background Isolate using pure Uint8List
      final keyBytes = await _getOrGenerateKeyBytes();
      final directory = await getApplicationDocumentsDirectory();
      final encPath = '${directory.path}/book_$bookId.enc';

      await _runEncryptFileIsolate(rawPath, encPath, keyBytes);

      // 3. Update Local Record
      final books = await getDownloadedBooks();
      books.removeWhere((b) => b.id == bookId);

      books.add(OfflineBook(
        id: bookId,
        filePath: encPath,
        downloadDate: DateTime.now().toIso8601String(),
        bookName: bookData.name.validate(value: "Book"),
        authorName: bookData.authorName.validate(value: "Unknown Author"),
        bookImage: bookData.logo.validate(),
        isPremium: bookData.isPremium,
        fileType: bookData.type,
        unlockExpiry: bookData.unlockExpiresAt,
      ));

      await sharedPreferences.setString(
        _booksPrefsKey,
        jsonEncode(books.map((b) => b.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('Download Failed: $e');
      rethrow;
    } finally {
      if (rawTempFile != null) {
        try {
          if (await rawTempFile.exists()) {
            await rawTempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Decrypts an offline book inside a background Isolate to a private temp file.
  /// Opening via SfPdfViewer.file(file) avoids MethodChannel Uint8List copies (OOM crash fix)
  /// and keeps the Android UI thread 100% responsive (ANR fix).
  Future<File?> getDecryptedBookFile(String bookId, {bool isPremiumUser = false}) async {
    try {
      final books = await getDownloadedBooks();
      final book = books.firstWhere(
        (b) => b.id == bookId,
        orElse: () => OfflineBook(id: '', filePath: '', downloadDate: ''),
      );

      if (book.id.isEmpty) return null;

      final encFile = File(book.filePath);
      if (!await encFile.exists()) return null;

      // 24-hour unlock expiry check for non-premium users
      if (!isPremiumUser && book.isPremium == '1') {
        if (book.unlockExpiry != null) {
          final expiry = DateTime.parse(book.unlockExpiry!);
          if (DateTime.now().isAfter(expiry)) {
            debugPrint('Access expired for book: $bookId');
            return null;
          }
        } else {
          debugPrint('No access for premium book: $bookId');
          return null;
        }
      }

      final keyBytes = await _getOrGenerateKeyBytes();
      final tempDir = await getTemporaryDirectory();
      final outPath = '${tempDir.path}/$_tempDecryptedPrefix${bookId}_${DateTime.now().millisecondsSinceEpoch}.pdf';

      await _runDecryptFileIsolate(book.filePath, outPath, keyBytes);
      final outFile = File(outPath);
      return await outFile.exists() ? outFile : null;
    } catch (e) {
      debugPrint('Decryption to file failed: $e');
      return null;
    }
  }

  /// Legacy compatibility helper (now also runs in background Isolate)
  Future<Uint8List?> getDecryptedBook(String bookId, {bool isPremiumUser = false}) async {
    try {
      final books = await getDownloadedBooks();
      final book = books.firstWhere(
        (b) => b.id == bookId,
        orElse: () => OfflineBook(id: '', filePath: '', downloadDate: ''),
      );

      if (book.id.isEmpty) return null;
      final encFile = File(book.filePath);
      if (!await encFile.exists()) return null;

      if (!isPremiumUser && book.isPremium == '1') {
        if (book.unlockExpiry != null) {
          final expiry = DateTime.parse(book.unlockExpiry!);
          if (DateTime.now().isAfter(expiry)) return null;
        } else {
          return null;
        }
      }

      final keyBytes = await _getOrGenerateKeyBytes();
      return await _runDecryptBytesFromFileIsolate(book.filePath, keyBytes);
    } catch (e) {
      debugPrint('Decryption Failed: $e');
      return null;
    }
  }

  /// Sweep any leftover temporary decrypted PDF files from previous crashed sessions
  Future<void> cleanupTempDecryptedFiles() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return;
      await for (final entity in tempDir.list()) {
        if (entity is File) {
          final name = entity.uri.pathSegments.isNotEmpty ? entity.uri.pathSegments.last : '';
          if (name.startsWith(_tempDecryptedPrefix) || name.startsWith('litrex_dl_')) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      debugPrint('Temp decrypted cleanup error: $e');
    }
  }

  // Remove Download
  Future<void> removeBook(String bookId) async {
    final books = await getDownloadedBooks();
    final bookIndex = books.indexWhere((b) => b.id == bookId);

    if (bookIndex != -1) {
      final book = books[bookIndex];
      final file = File(book.filePath);
      if (await file.exists()) {
        await file.delete();
      }

      books.removeAt(bookIndex);
      await sharedPreferences.setString(
        _booksPrefsKey,
        jsonEncode(books.map((b) => b.toJson()).toList()),
      );
    }
  }

  // Clear All Downloads
  Future<void> clearAllBooks() async {
    final books = await getDownloadedBooks();
    for (final book in books) {
      final file = File(book.filePath);
      if (await file.exists()) {
        await file.delete();
      }
    }

    await sharedPreferences.remove(_booksPrefsKey);
    await cleanupTempDecryptedFiles();
  }
}
