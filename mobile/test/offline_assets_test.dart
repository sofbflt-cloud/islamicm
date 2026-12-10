import 'package:flutter_test/flutter_test.dart';
import 'package:muslim_ai/offline_services.dart';

void main() {
  group('Shamela direct download URL validation', () {
    test('accepts HTTPS direct download URLs', () {
      expect(
        LocalShamelaLibrary.isValidDownloadUrl(
          'https://dev.shamela.ws/downloads/shamela-database-1448.zip',
        ),
        isTrue,
      );
      expect(
        LocalShamelaLibrary.isValidDownloadUrl(
          'https://download123.mediafire.com/abc/library.zip?token=abc',
        ),
        isTrue,
      );
    });

    test('rejects plain HTTP, malformed and user-info URLs', () {
      expect(
        LocalShamelaLibrary.isValidDownloadUrl('http://example.com/library.zip'),
        isFalse,
      );
      expect(LocalShamelaLibrary.isValidDownloadUrl('not a url'), isFalse);
      expect(
        LocalShamelaLibrary.isValidDownloadUrl(
          'https://user:password@example.com/library.zip',
        ),
        isFalse,
      );
    });

    test('the official Shamela download URL is HTTPS', () {
      expect(
        LocalShamelaLibrary.isValidDownloadUrl(shamelaOfficialDatabaseUrl),
        isTrue,
      );
    });
  });

  test('local library hits expose a source citation without external URL', () {
    const hit = OfflineLibraryHit(
      title: 'صحيح البخاري',
      text: 'نص حديث تجريبي للتحقق من بطاقة المرجع.',
      databaseName: 'books.db',
      page: '42',
    );

    final source = hit.toSourceMap();
    expect(source['title'], contains('صحيح البخاري'));
    expect(source['title'], contains('42'));
    expect(source['url'], isEmpty);
  });

  test('local model catalog points to a GGUF file', () {
    expect(OfflineModelService.modelFileName, endsWith('.gguf'));
    expect(OfflineModelService.modelUrl, startsWith('https://'));
    expect(OfflineModelService.modelSizeLabel, isNotEmpty);
  });
}


  group('Local model memory preflight', () {
    const safeStats = DeviceRuntimeStats(
      totalRamBytes: 8 * 1024 * 1024 * 1024,
      availableRamBytes: 3 * 1024 * 1024 * 1024,
      memoryThresholdBytes: 256 * 1024 * 1024,
      lowMemory: false,
      lowRamDevice: false,
      maxHeapBytes: 2 * 1024 * 1024 * 1024,
      totalStorageBytes: 128 * 1024 * 1024 * 1024,
      availableStorageBytes: 32 * 1024 * 1024 * 1024,
    );

    test('allows a device with a safe RAM margin', () {
      expect(
        OfflineModelService.instance.localModelMemoryError(safeStats),
        isNull,
      );
    });

    test('rejects a low-memory device before creating the native engine', () {
      const lowStats = DeviceRuntimeStats(
        totalRamBytes: 3 * 1024 * 1024 * 1024,
        availableRamBytes: 700 * 1024 * 1024,
        memoryThresholdBytes: 300 * 1024 * 1024,
        lowMemory: true,
        lowRamDevice: true,
        maxHeapBytes: 1024 * 1024 * 1024,
        totalStorageBytes: 64 * 1024 * 1024 * 1024,
        availableStorageBytes: 8 * 1024 * 1024 * 1024,
      );
      expect(
        OfflineModelService.instance.localModelMemoryError(lowStats),
        contains('ذاكرة الهاتف غير كافية'),
      );
    });

    test('reports unavailable device metrics instead of guessing', () {
      expect(
        OfflineModelService.instance.localModelMemoryError(null),
        contains('تعذر قراءة ذاكرة الجهاز'),
      );
    });
  });

  test('formats downloaded file sizes with binary units', () {
    expect(formatStorageBytes(1024), '1.00 KB');
    expect(formatStorageBytes(1024 * 1024), '1.00 MB');
    expect(formatStorageBytes(null), 'غير متاح');
  });
