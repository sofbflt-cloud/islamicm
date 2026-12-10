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
