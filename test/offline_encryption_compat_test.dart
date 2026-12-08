import 'dart:isolate';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_ebook/utils/OfflineReadingService.dart';
import 'package:mighty_ebook/utils/Extensions/Commons.dart';

void main() {
  group('OfflineReadingService AES backward compatibility', () {
    test('decrypts legacy [IV + AES-CBC] bytes byte-for-byte inside Isolate', () async {
      final key = encrypt.Key.fromLength(32);
      final iv = encrypt.IV.fromLength(16);
      final plain = Uint8List.fromList(List<int>.generate(128 * 1024, (i) => i % 251));

      // Simulate legacy on-disk format: iv.bytes + encrypter.encryptBytes(plain, iv: iv).bytes
      final legacyEncrypter = encrypt.Encrypter(encrypt.AES(key));
      final legacyEncrypted = legacyEncrypter.encryptBytes(plain, iv: iv);
      final legacyDiskBytes = Uint8List.fromList(iv.bytes + legacyEncrypted.bytes);

      // Decrypt with new Isolate-safe pure Uint8List helper
      final decrypted = await Isolate.run(() => decryptBytesPure(legacyDiskBytes, key.bytes));
      expect(decrypted, equals(plain));
    });

    test('new encryptBytesPure produces legacy-compatible bytes inside Isolate', () async {
      final key = encrypt.Key.fromSecureRandom(32);
      final plain = Uint8List.fromList(List<int>.generate(64 * 1024, (i) => (i * 7) % 256));

      final combined = await Isolate.run(() => encryptBytesPure(plain, key.bytes));
      expect(combined.length, greaterThan(plain.length));

      // Verify legacy decryptor can also read it
      final legacyIv = encrypt.IV(combined.sublist(0, 16));
      final legacyCipher = encrypt.Encrypted(combined.sublist(16));
      final legacyPlain = encrypt.Encrypter(encrypt.AES(key)).decryptBytes(legacyCipher, iv: legacyIv);
      expect(Uint8List.fromList(legacyPlain), equals(plain));

      // Verify new decryptor reads it identically
      final newPlain = await Isolate.run(() => decryptBytesPure(combined, key.bytes));
      expect(newPlain, equals(plain));
    });
  });

  group('parseHtmlString fast path', () {
    test('returns plain titles immediately without altering text', () {
      expect(parseHtmlString('Suç ve Ceza'), equals('Suç ve Ceza'));
      expect(parseHtmlStringWidget('Ardıç 3'), equals('Ardıç 3'));
      expect(parseHtmlString(''), equals(''));
      expect(parseHtmlString(null), equals(''));
    });

    test('strips HTML tags and decodes entities when present', () {
      expect(parseHtmlString('<p>Merhaba &amp; Dünya</p>'), equals('Merhaba & Dünya'));
      expect(parseHtmlStringWidget('&lt;b&gt;Test&lt;/b&gt;'), equals('Test'));
    });
  });
}
