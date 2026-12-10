import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter_archive/flutter_archive.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart' as llama;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'shamela_cp500.dart';

const shamelaMediaFireShareUrl =
    'https://www.mediafire.com/file/9qhrh41blhztann/shamela-linux-1448.11.zip/file';
const shamelaOfficialDatabaseUrl =
    'https://dev.shamela.ws/downloads/shamela-database-1448.zip';

class OfflineAssetException implements Exception {
  const OfflineAssetException(this.message);
  final String message;
  @override
  String toString() => message;
}

class OfflineLibraryHit {
  const OfflineLibraryHit({
    required this.title,
    required this.text,
    required this.databaseName,
    this.page,
  });

  final String title;
  final String text;
  final String databaseName;
  final String? page;

  String get citationLabel {
    final pageLabel = page == null || page!.isEmpty ? '' : '، ص ' + page!;
    return title + pageLabel + ' — المكتبة الشاملة';
  }

  Map<String, dynamic> toSourceMap() => {
        'title': citationLabel,
        'kind': 'مرجع محلي من المكتبة الشاملة',
        'url': '',
        'database': databaseName,
      };
}

class _SqliteTableSpec {
  const _SqliteTableSpec({
    required this.databasePath,
    required this.databaseName,
    required this.table,
    required this.textColumns,
    this.titleColumn,
    this.pageColumn,
  });

  final String databasePath;
  final String databaseName;
  final String table;
  final List<String> textColumns;
  final String? titleColumn;
  final String? pageColumn;

  Map<String, dynamic> toJson() => {
        'databasePath': databasePath,
        'databaseName': databaseName,
        'table': table,
        'textColumns': textColumns,
        'titleColumn': titleColumn,
        'pageColumn': pageColumn,
      };

  factory _SqliteTableSpec.fromJson(Map<String, dynamic> json) =>
      _SqliteTableSpec(
        databasePath: json['databasePath'] as String,
        databaseName: json['databaseName'] as String,
        table: json['table'] as String,
        textColumns: (json['textColumns'] as List).cast<String>(),
        titleColumn: json['titleColumn'] as String?,
        pageColumn: json['pageColumn'] as String?,
      );
}

/// Downloads and installs an authorized Shamela data archive in app-private
/// storage. The archive itself is never opened in another app or browser.
class LocalShamelaLibrary {
  LocalShamelaLibrary._();
  static final LocalShamelaLibrary instance = LocalShamelaLibrary._();

  static const _maxDatabaseFiles = 12000;
  static const _maxTableSpecs = 12000;
  static const _maxSearchSpecs = 120;

  Future<Directory> _supportDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'muslim'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<Directory> get _libraryDirectory async =>
      Directory(p.join((await _supportDirectory()).path, 'shamela'));

  Future<File> get _indexFile async =>
      File(p.join((await _libraryDirectory).path, '.muslim-library-index.json'));

  Future<File> get _narratorIndexFile async =>
      File(p.join((await _libraryDirectory).path, '.muslim-narrators.sqlite'));

  Future<int> get indexedTableCount async => (await _readIndex()).length;

  Future<int> get indexedDatabaseCount async =>
      (await _readIndex()).map((item) => item.databasePath).toSet().length;

  Future<int> get indexedNarratorCount async {
    final file = await _narratorIndexFile;
    if (!await file.exists()) return 0;
    Database? db;
    try {
      db = await openDatabase(file.path, readOnly: true, singleInstance: false);
      final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM narrator_records');
      return (rows.first['total'] as int?) ?? 0;
    } catch (_) {
      return 0;
    } finally {
      await db?.close();
    }
  }

  Future<bool> get isInstalled async => (await _indexFile).exists();

  static bool isValidDownloadUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    final host = uri.host.toLowerCase();
    final mediaFireShare = (host == 'mediafire.com' || host == 'www.mediafire.com') &&
        uri.pathSegments.length >= 3 && uri.pathSegments.first == 'file';
    final mediaFireDirect = host.endsWith('.mediafire.com');
    final officialShamela = host == 'dev.shamela.ws' &&
        uri.path.toLowerCase().startsWith('/downloads/');
    return mediaFireShare || mediaFireDirect || officialShamela;
  }

  Future<String> _resolveArchiveUrl(String value) async {
    final uri = Uri.parse(value.trim());
    final host = uri.host.toLowerCase();
    if (host != 'mediafire.com' && host != 'www.mediafire.com') return uri.toString();

    final response = await http.get(
      uri,
      headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Mobile Safari/537.36'},
    ).timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      throw OfflineAssetException('تعذر فتح صفحة MediaFire (HTTP ${response.statusCode}). جرّب رابط البيانات الرسمي.');
    }

    final bytes = response.bodyBytes;
    if (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      return response.request?.url.toString() ?? uri.toString();
    }

    final html = utf8.decode(bytes, allowMalformed: true)
        .replaceAll('&amp;', '&')
        .replaceAll('&#x2F;', '/')
        .replaceAll(r'\/', '/');
    final patterns = <RegExp>[
      RegExp('id=["' + "'" + ']downloadButton["' + "'" + r'][^>]*href=["' + "'" + r']([^"' + "'" + r']+)["' + "'" + r']', caseSensitive: false),
      RegExp(r'href=["' + "'" + r'](https?://download[^"' + "'" + r']*mediafire\.com/[^"' + "'" + r']+)["' + "'" + r']', caseSensitive: false),
      RegExp(r'data-download-url=["' + "'" + r']([^"' + "'" + r']+)["' + "'" + r']', caseSensitive: false),
    ];
    String? candidate;
    for (final pattern in patterns) {
      final match = pattern.firstMatch(html);
      if (match != null) {
        candidate = match.group(1);
        if (candidate != null && candidate.startsWith('http')) break;
      }
    }
    if (candidate == null) {
      throw const OfflineAssetException(
        'رابط MediaFire المرسل هو صفحة مشاركة، ولم يظهر رابط تنزيل مباشر في الصفحة. استخدم زر «البيانات الكاملة الرسمية» أو ضع رابط التحميل المباشر من MediaFire.',
      );
    }
    candidate = candidate.replaceAll('&amp;', '&').replaceAll(r'\/', '/');
    final direct = Uri.tryParse(candidate);
    if (direct == null || direct.scheme != 'https' ||
        !direct.host.toLowerCase().endsWith('mediafire.com')) {
      throw const OfflineAssetException('لم أتمكن من التحقق من رابط التنزيل المباشر في MediaFire.');
    }
    return direct.toString();
  }

  Future<void> downloadAndInstall(
    String url, {
    void Function(double progress)? onDownloadProgress,
    void Function(double progress)? onExtractProgress,
  }) async {
    final inputUrl = url.trim();
    if (!isValidDownloadUrl(inputUrl)) {
      throw const OfflineAssetException(
        'أدخل رابط HTTPS مباشراً لملف ZIP. لا تستخدم رابط صفحة المشاركة أو رابطاً غير مشفر.',
      );
    }

    final cleanUrl = await _resolveArchiveUrl(inputUrl);
    final support = await _supportDirectory();
    final downloadDirectory = Directory(p.join(support.path, 'downloads'));
    await downloadDirectory.create(recursive: true);

    final task = DownloadTask(
      url: cleanUrl,
      headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Mobile Safari/537.36'},
      filename: 'shamela-database.zip',
      baseDirectory: BaseDirectory.applicationSupport,
      directory: 'muslim/downloads',
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 5,
      displayName: 'تنزيل بيانات المكتبة الشاملة',
      metaData: 'shamela-library',
    );

    final result = await FileDownloader().download(
      task,
      onProgress: (progress) => onDownloadProgress?.call(progress),
    );
    if (result.status != TaskStatus.complete) {
      throw OfflineAssetException(
        'لم يكتمل تنزيل المكتبة (' + result.status.name + '). تحقق من الاتصال والمساحة المتاحة ثم أعد المحاولة.',
      );
    }

    final archiveFile =
        File(p.join(downloadDirectory.path, 'shamela-database.zip'));
    if (!await archiveFile.exists() || await archiveFile.length() < 100) {
      throw const OfflineAssetException(
        'ملف التنزيل غير مكتمل أو ليس ملف ZIP صالحاً.',
      );
    }
    RandomAccessFile? zipHandle;
    try {
      zipHandle = await archiveFile.open();
      final signature = await zipHandle.read(4);
      if (signature.length < 2 || signature[0] != 0x50 || signature[1] != 0x4B) {
        throw const OfflineAssetException(
          'الخادم أعاد صفحة ويب بدلاً من ملف ZIP. أعد إدخال رابط تنزيل مباشر أو استخدم رابط البيانات الرسمية.',
        );
      }
    } finally {
      await zipHandle?.close();
    }

    final staging = Directory(p.join(support.path, 'shamela-staging'));
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);

    try {
      await ZipFile.extractToDirectory(
        zipFile: archiveFile,
        destinationDir: staging,
        onExtracting: (entry, progress) {
          onExtractProgress?.call(progress);
          final normalized = entry.name.replaceAll('\\\\', '/').toLowerCase();
          final parts = normalized.split('/');
          final isDatabasePath = parts.contains('database');
          final isDatabaseFile = !entry.isDirectory &&
              RegExp(r'\\.(db|sqlite|sqlite3|s3db)
      );
    } catch (error) {
      if (await staging.exists()) await staging.delete(recursive: true);
      throw OfflineAssetException(
        'تم تنزيل الملف، لكن تعذر فك ضغطه. تحقق من أن الرابط يشير إلى ZIP سليم. التفاصيل: ' + error.toString(),
      );
    }

    final stagedSpecs = await _scanSqliteFiles(staging);
    final stagedNarratorCount = await _buildShamelaNarratorIndex(staging);
    if (stagedSpecs.isEmpty && stagedNarratorCount == 0) {
      if (await staging.exists()) await staging.delete(recursive: true);
      throw const OfflineAssetException(
        'فك الضغط اكتمل، لكن لم أجد قواعد بيانات الشاملة المعروفة. لم أستبدل النسخة الحالية. استخدم مجلد البيانات الكامل من موقع الشاملة أو ملف ZIP يحتوي على مجلد database.',
      );
    }

    final installed = await _libraryDirectory;
    final backup = Directory(p.join(support.path, 'shamela-backup'));
    if (await backup.exists()) await backup.delete(recursive: true);
    if (await installed.exists()) await installed.rename(backup.path);

    try {
      await staging.rename(installed.path);
    } catch (_) {
      if (await backup.exists() && !await installed.exists()) {
        await backup.rename(installed.path);
      }
      rethrow;
    }

    final newSpecs = stagedSpecs
        .map((item) => _SqliteTableSpec(
              databasePath:
                  item.databasePath.replaceFirst(staging.path, installed.path),
              databaseName: item.databaseName,
              table: item.table,
              textColumns: item.textColumns,
              titleColumn: item.titleColumn,
              pageColumn: item.pageColumn,
            ))
        .toList(growable: false);

    final index = File(p.join(installed.path, '.muslim-library-index.json'));
    await index.writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'tables': newSpecs.map((item) => item.toJson()).toList(),
        'narratorEntries': stagedNarratorCount,
      }),
      flush: true,
    );

    if (await backup.exists()) await backup.delete(recursive: true);
    if (await archiveFile.exists()) await archiveFile.delete();
  }

  Future<void> deleteLibrary() async {
    final directory = await _libraryDirectory;
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<List<OfflineLibraryHit>> search(
    String query, {
    int limit = 5,
  }) async {
    final needle = _normalize(query);
    if (needle.length < 2) return const [];

    final specs = await _readIndex();
    if (specs.isEmpty) return const [];

    final hits = <OfflineLibraryHit>[];
    final seen = <String>{};
    final safeLimit = limit.clamp(1, 12);
    final perTableLimit = (safeLimit / 2).ceil();

    for (final spec in specs.take(_maxSearchSpecs)) {
      if (hits.length >= safeLimit) break;
      Database? database;
      try {
        if (!await File(spec.databasePath).exists()) continue;
        database = await openDatabase(
          spec.databasePath,
          readOnly: true,
          singleInstance: false,
        );

        final columns = spec.textColumns.take(4).toList();
        if (columns.isEmpty) continue;
        final clauses = columns
            .map((column) => _normalizedSqlColumn(column) + ' LIKE ?');
        final where = clauses.join(' OR ');
        final parameters = <Object?>[
          for (var index = 0; index < columns.length; index++) '%$needle%',
          perTableLimit,
        ];

        var rows = await database.rawQuery(
          'SELECT * FROM ' + _quoteIdentifier(spec.table) +
              ' WHERE (' + where + ') LIMIT ?',
          parameters,
        );

        if (rows.isEmpty) {
          final words = needle
              .split(RegExp(r'\s+'))
              .where((word) => word.length >= 3)
              .take(3)
              .toList();
          if (words.isNotEmpty) {
            final anyWordClauses = <String>[];
            final anyWordParameters = <Object?>[];
            for (final word in words) {
              for (final column in columns) {
                anyWordClauses.add(_normalizedSqlColumn(column) + ' LIKE ?');
                anyWordParameters.add('%$word%');
              }
            }
            rows = await database.rawQuery(
              'SELECT * FROM ' + _quoteIdentifier(spec.table) +
                  ' WHERE (' + anyWordClauses.join(' OR ') + ') LIMIT ?',
              [...anyWordParameters, perTableLimit],
            );
          }
        }

        for (final row in rows) {
          final content = _bestText(row, columns);
          if (content.length < 35) continue;
          final title = _stringValue(row, spec.titleColumn) ??
              p.basenameWithoutExtension(spec.databaseName);
          final page = _stringValue(row, spec.pageColumn);
          final key = spec.databaseName + '|' + title + '|' +
              (page ?? '') + '|' + content.hashCode.toString();
          if (!seen.add(key)) continue;
          hits.add(OfflineLibraryHit(
            title: title,
            text: _cleanText(content),
            databaseName: spec.databaseName,
            page: page,
          ));
          if (hits.length >= safeLimit) break;
        }
      } catch (_) {
        // A malformed/unsupported database must not block the other books.
      } finally {
        await database?.close();
      }
    }

    return hits;
  }

  Future<List<_SqliteTableSpec>> _readIndex() async {
    final file = await _indexFile;
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      final rows = (decoded as Map<String, dynamic>)['tables'] as List? ?? [];
      return rows
          .whereType<Map>()
          .map((row) => _SqliteTableSpec.fromJson(
                Map<String, dynamic>.from(row),
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<_SqliteTableSpec>> _scanSqliteFiles(Directory root) async {
    final specs = <_SqliteTableSpec>[];
    var scanned = 0;
    await for (final entity
        in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      if (!(name.endsWith('.db') ||
          name.endsWith('.sqlite') ||
          name.endsWith('.sqlite3') ||
          name.endsWith('.s3db'))) {
        continue;
      }
      scanned++;
      if (scanned > _maxDatabaseFiles) break;
      if (!await _hasSqliteHeader(entity)) continue;

      Database? database;
      try {
        database = await openDatabase(
          entity.path,
          readOnly: true,
          singleInstance: false,
        );
        final tables = await database.rawQuery(
          "SELECT name FROM sqlite_master "
          "WHERE type='table' AND name NOT LIKE 'sqlite_%' "
          'ORDER BY name LIMIT 120',
        );
        for (final tableRow in tables) {
          if (specs.length >= _maxTableSpecs) break;
          final table = tableRow['name']?.toString() ?? '';
          if (table.isEmpty) continue;
          final columns = await database.rawQuery(
            'PRAGMA table_info(' + _quoteIdentifier(table) + ')',
          );

          final textColumns = <String>[];
          for (final column in columns) {
            final columnName = column['name']?.toString() ?? '';
            final type = column['type']?.toString().toUpperCase() ?? '';
            if (columnName.isEmpty) continue;
            final likelyText = RegExp(
              r'(nass|text|body|content|matn|txt|book|page|arabic|النص|المتن|المحتوى)',
              caseSensitive: false,
            ).hasMatch(columnName);
            final textType = type.contains('TEXT') ||
                type.contains('CHAR') ||
                type.contains('CLOB');
            if (likelyText || textType) textColumns.add(columnName);
          }

          if (textColumns.isEmpty) continue;
          final ranked = textColumns.toList()
            ..sort((a, b) => _columnRank(b).compareTo(_columnRank(a)));
          final selected = ranked.take(4).toList();
          final names = columns
              .map((item) => item['name']?.toString() ?? '')
              .toSet();
          final titleColumn = _firstColumn(
            names,
            r'(title|book.?name|name|اسم.?الكتاب|عنوان)',
          );
          final pageColumn = _firstColumn(
            names,
            r'(page.?no|page.?number|page|safha|رقم.?الصفحة|الصفحة|ص)',
          );

          specs.add(_SqliteTableSpec(
            databasePath: entity.path,
            databaseName: p.basename(entity.path),
            table: table,
            textColumns: selected,
            titleColumn: titleColumn,
            pageColumn: pageColumn,
          ));
        }
      } catch (_) {
        // Continue scanning the rest of the extracted archive.
      } finally {
        await database?.close();
      }
    }
    return specs;
  }

  static Future<bool> _hasSqliteHeader(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final bytes = await handle.read(16);
      return ascii.decode(bytes, allowInvalid: true).startsWith('SQLite format 3');
    } catch (_) {
      return false;
    } finally {
      await handle?.close();
    }
  }

  static String _quoteIdentifier(String value) =>
      '"' + value.replaceAll('"', '""') + '"';

  static String _normalizedSqlColumn(String column) {
    var expression = 'CAST(' + _quoteIdentifier(column) + ' AS TEXT)';
    const marks = [
      'َ', 'ً', 'ُ', 'ٌ', 'ِ', 'ٍ', 'ْ', 'ّ', 'ٰ',
      'ٖ', 'ٗ', '٘', 'ٙ', 'ٚ', 'ٛ', 'ٜ', 'ٝ', 'ٞ',
      'ٟ', 'ۖ', 'ۗ', 'ۘ', 'ۙ', 'ۚ', 'ۛ', 'ۜ', '۞',
      '۟', '۠', 'ۡ', 'ۢ', 'ۣ', 'ۤ', 'ۥ', 'ۦ', 'ۧ',
      'ۨ', '۩', '۪', '۫', '۬', 'ۭ',
    ];
    for (final mark in marks) {
      expression = 'REPLACE(' + expression + ', \'' + mark + '\', \'\')';
    }
    return expression;
  }

  static String _normalize(String value) {
    return value
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? _firstColumn(Set<String> names, String pattern) {
    final matcher = RegExp(pattern, caseSensitive: false);
    for (final name in names) {
      if (matcher.hasMatch(name)) return name;
    }
    return null;
  }

  static int _columnRank(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('nass') || lower.contains('matn') || lower == 'text') {
      return 100;
    }
    if (lower.contains('content') || lower.contains('body')) return 80;
    if (lower.contains('page') || lower.contains('txt')) return 50;
    return 10;
  }

  static String? _stringValue(Map<String, Object?> row, String? column) {
    if (column == null) return null;
    final value = row[column];
    return value?.toString();
  }

  static String _bestText(Map<String, Object?> row, List<String> columns) {
    var best = '';
    for (final column in columns) {
      final value = row[column];
      if (value == null) continue;
      final text = value.toString();
      if (text.length > best.length) best = text;
    }
    return best;
  }

  static String _cleanText(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// On-device GGUF inference using llama.cpp. The model remains inside the
/// application's private support directory and is never uploaded to Cloudflare.
class OfflineModelService {
  OfflineModelService._() {
    _controller = llama.LlamaController();
  }

  static final OfflineModelService instance = OfflineModelService._();

  static const modelName = 'Qwen3-1.7B-Q4_K_M';
  static const modelFileName = 'qwen3-1.7b-q4_k_m.gguf';
  static const modelSizeLabel = '1.28 GB';
  static const modelUrl =
      'https://huggingface.co/ggml-org/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf?download=true';

  late llama.LlamaController _controller;
  bool _loaded = false;

  Stream<double> get loadProgress => _controller.loadProgress;

  Future<Directory> _modelDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'muslim', 'models'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> get _modelFile async =>
      File(p.join((await _modelDirectory()).path, modelFileName));

  Future<bool> get isDownloaded async => (await _modelFile).exists();

  Future<bool> get isLoaded async {
    try {
      _loaded = await _controller.isModelLoaded();
    } catch (_) {
      _loaded = false;
    }
    return _loaded;
  }

  Future<void> download({
    void Function(double progress)? onProgress,
  }) async {
    final directory = await _modelDirectory();
    final task = DownloadTask(
      url: modelUrl,
      filename: modelFileName,
      baseDirectory: BaseDirectory.applicationSupport,
      directory: 'muslim/models',
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 5,
      displayName: 'تنزيل نموذج مسلم المحلي',
      metaData: 'qwen3-1.7b-gguf',
    );

    final result = await FileDownloader().download(
      task,
      onProgress: (progress) => onProgress?.call(progress),
    );
    if (result.status != TaskStatus.complete) {
      throw OfflineAssetException(
        'لم يكتمل تنزيل النموذج (' + result.status.name + '). تحقق من الاتصال والمساحة المتاحة ثم أعد المحاولة.',
      );
    }

    final file = File(p.join(directory.path, modelFileName));
    if (!await file.exists() || await file.length() < 500 * 1024 * 1024) {
      throw const OfflineAssetException(
        'ملف النموذج أصغر من الحجم المتوقع، أعد تنزيله.',
      );
    }

    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final magic = ascii.decode(await handle.read(4), allowInvalid: true);
      if (magic != 'GGUF') {
        await file.delete();
        throw const OfflineAssetException(
          'الملف الذي نُزّل ليس نموذج GGUF صالحاً.',
        );
      }
    } finally {
      await handle?.close();
    }
  }

  Future<void> load() async {
    if (!Platform.isAndroid) {
      throw const OfflineAssetException(
        'تشغيل النموذج المحلي متاح في نسخة Android الحالية فقط.',
      );
    }

    final file = await _modelFile;
    if (!await file.exists()) {
      throw const OfflineAssetException('نزّل النموذج المحلي أولاً.');
    }
    if (await isLoaded) return;

    final gpu = await _controller.detectGpu();
    await _controller.loadModel(
      modelPath: file.path,
      threads: 4,
      contextSize: 2048,
      gpuLayers: gpu.recommendedGpuLayers,
    );

    _loaded = await _controller.isModelLoaded();
    if (!_loaded) {
      throw const OfflineAssetException(
        'تعذر تحميل النموذج إلى الذاكرة. قد لا تتوفر ذاكرة كافية على هذا الجهاز.',
      );
    }
  }

  Stream<String> generate({
    required String question,
    required List<OfflineLibraryHit> references,
    List<Map<String, String>> history = const [],
  }) async* {
    if (!await isLoaded) {
      throw const OfflineAssetException(
        'النموذج المحلي غير محمّل في الذاكرة. افتح صفحة المكتبة واضغط تشغيل النموذج.',
      );
    }

    final context = references.isEmpty
        ? 'لم يتم العثور على مقاطع من المكتبة المحلية لهذا السؤال.'
        : references
            .map((hit) => '[' + hit.citationLabel + ']\n' +
                hit.text.substring(0, hit.text.length.clamp(0, 1600).toInt()))
            .join('\n\n---\n\n');

    final messages = <llama.ChatMessage>[
      llama.ChatMessage(
        role: 'system',
        content: 'أنت مساعد مسلم يعمل محلياً دون اتصال بالإنترنت. '
            'أجب بالعربية الواضحة وبأسلوب دقيق ومحترم. '
            'عند ورود مقاطع من المكتبة الشاملة، اعتمد عليها أولاً، '
            'وانسب كل نقل إلى عنوانه وصفحته كما وردا. '
            'لا تخترع أحاديث أو آيات أو أسماء كتب أو أرقام صفحات. '
            'إذا لم تكن المقاطع كافية لإثبات حكم شرعي فصرّح بأن الدليل المحلي غير كافٍ، '
            'واطلب الرجوع إلى عالم مؤهل. لا تدّع أنك فتوى أو أنك تتصل بالإنترنت.',
      ),
      for (final item in history.take(6))
        if (item['role'] == 'user' || item['role'] == 'assistant')
          llama.ChatMessage(
            role: item['role']!,
            content: item['content'] ?? '',
          ),
      llama.ChatMessage(
        role: 'user',
        content: 'السؤال:\n' + question + '\n\n'
            'مقاطع المكتبة الشاملة المحلية:\n' + context + '\n\n'
            'اكتب إجابة موجزة موثقة بقدر ما تسمح به المقاطع. '
            'إن لم توجد إحالة صريحة فلا تنسب قولاً إلى مصدر.',
      ),
    ];

    yield* _controller.generateChat(
      messages: messages,
      maxTokens: 512,
      temperature: 0.35,
      topP: 0.85,
      topK: 30,
      repeatPenalty: 1.12,
    );
  }

  Future<void> unload() async {
    if (_loaded) {
      await _controller.dispose();
      _controller = llama.LlamaController();
      _loaded = false;
    }
  }

  Future<void> deleteModel() async {
    await unload();
    final file = await _modelFile;
    if (await file.exists()) await file.delete();
  }
}
).hasMatch(normalized);
          final isLuceneStore = normalized.contains('/store/') ||
              normalized.startsWith('store/');
          return (isDatabasePath || isDatabaseFile || isLuceneStore)
              ? ZipFileOperation.includeItem
              : ZipFileOperation.skipItem;
        },
      );
    } catch (error) {
      if (await staging.exists()) await staging.delete(recursive: true);
      throw OfflineAssetException(
        'تم تنزيل الملف، لكن تعذر فك ضغطه. تحقق من أن الرابط يشير إلى ZIP سليم. التفاصيل: ' + error.toString(),
      );
    }

    final stagedSpecs = await _scanSqliteFiles(staging);
    if (stagedSpecs.isEmpty) {
      throw const OfflineAssetException(
        'اكتمل فك ضغط الأرشيف، لكن لم يُعثر على جداول SQLite قابلة للبحث. لم أستبدل المكتبة الحالية. أرسل ملف الأرشيف أو قائمة محتوياته حتى نضيف محولاً لتنسيقه الحقيقي.',
      );
    }

    final installed = await _libraryDirectory;
    final backup = Directory(p.join(support.path, 'shamela-backup'));
    if (await backup.exists()) await backup.delete(recursive: true);
    if (await installed.exists()) await installed.rename(backup.path);

    try {
      await staging.rename(installed.path);
    } catch (_) {
      if (await backup.exists() && !await installed.exists()) {
        await backup.rename(installed.path);
      }
      rethrow;
    }

    final newSpecs = stagedSpecs
        .map((item) => _SqliteTableSpec(
              databasePath:
                  item.databasePath.replaceFirst(staging.path, installed.path),
              databaseName: item.databaseName,
              table: item.table,
              textColumns: item.textColumns,
              titleColumn: item.titleColumn,
              pageColumn: item.pageColumn,
            ))
        .toList(growable: false);

    final index = File(p.join(installed.path, '.muslim-library-index.json'));
    await index.writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'tables': newSpecs.map((item) => item.toJson()).toList(),
      }),
      flush: true,
    );

    if (await backup.exists()) await backup.delete(recursive: true);
    if (await archiveFile.exists()) await archiveFile.delete();
  }

  Future<void> deleteLibrary() async {
    final directory = await _libraryDirectory;
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<List<OfflineLibraryHit>> search(
    String query, {
    int limit = 5,
  }) async {
    final needle = _normalize(query);
    if (needle.length < 2) return const [];

    final specs = await _readIndex();
    if (specs.isEmpty) return const [];

    final hits = <OfflineLibraryHit>[];
    final seen = <String>{};
    final safeLimit = limit.clamp(1, 12);
    final perTableLimit = (safeLimit / 2).ceil();

    for (final spec in specs.take(_maxSearchSpecs)) {
      if (hits.length >= safeLimit) break;
      Database? database;
      try {
        if (!await File(spec.databasePath).exists()) continue;
        database = await openDatabase(
          spec.databasePath,
          readOnly: true,
          singleInstance: false,
        );

        final columns = spec.textColumns.take(4).toList();
        if (columns.isEmpty) continue;
        final clauses = columns
            .map((column) => _normalizedSqlColumn(column) + ' LIKE ?');
        final where = clauses.join(' OR ');
        final parameters = <Object?>[
          for (var index = 0; index < columns.length; index++) '%$needle%',
          perTableLimit,
        ];

        var rows = await database.rawQuery(
          'SELECT * FROM ' + _quoteIdentifier(spec.table) +
              ' WHERE (' + where + ') LIMIT ?',
          parameters,
        );

        if (rows.isEmpty) {
          final words = needle
              .split(RegExp(r'\s+'))
              .where((word) => word.length >= 3)
              .take(3)
              .toList();
          if (words.isNotEmpty) {
            final anyWordClauses = <String>[];
            final anyWordParameters = <Object?>[];
            for (final word in words) {
              for (final column in columns) {
                anyWordClauses.add(_normalizedSqlColumn(column) + ' LIKE ?');
                anyWordParameters.add('%$word%');
              }
            }
            rows = await database.rawQuery(
              'SELECT * FROM ' + _quoteIdentifier(spec.table) +
                  ' WHERE (' + anyWordClauses.join(' OR ') + ') LIMIT ?',
              [...anyWordParameters, perTableLimit],
            );
          }
        }

        for (final row in rows) {
          final content = _bestText(row, columns);
          if (content.length < 35) continue;
          final title = _stringValue(row, spec.titleColumn) ??
              p.basenameWithoutExtension(spec.databaseName);
          final page = _stringValue(row, spec.pageColumn);
          final key = spec.databaseName + '|' + title + '|' +
              (page ?? '') + '|' + content.hashCode.toString();
          if (!seen.add(key)) continue;
          hits.add(OfflineLibraryHit(
            title: title,
            text: _cleanText(content),
            databaseName: spec.databaseName,
            page: page,
          ));
          if (hits.length >= safeLimit) break;
        }
      } catch (_) {
        // A malformed/unsupported database must not block the other books.
      } finally {
        await database?.close();
      }
    }

    return hits;
  }

  Future<List<_SqliteTableSpec>> _readIndex() async {
    final file = await _indexFile;
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      final rows = (decoded as Map<String, dynamic>)['tables'] as List? ?? [];
      return rows
          .whereType<Map>()
          .map((row) => _SqliteTableSpec.fromJson(
                Map<String, dynamic>.from(row),
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<_SqliteTableSpec>> _scanSqliteFiles(Directory root) async {
    final specs = <_SqliteTableSpec>[];
    var scanned = 0;
    await for (final entity
        in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      if (!(name.endsWith('.db') ||
          name.endsWith('.sqlite') ||
          name.endsWith('.sqlite3') ||
          name.endsWith('.s3db'))) {
        continue;
      }
      scanned++;
      if (scanned > _maxDatabaseFiles) break;
      if (!await _hasSqliteHeader(entity)) continue;

      Database? database;
      try {
        database = await openDatabase(
          entity.path,
          readOnly: true,
          singleInstance: false,
        );
        final tables = await database.rawQuery(
          "SELECT name FROM sqlite_master "
          "WHERE type='table' AND name NOT LIKE 'sqlite_%' "
          'ORDER BY name LIMIT 120',
        );
        for (final tableRow in tables) {
          if (specs.length >= _maxTableSpecs) break;
          final table = tableRow['name']?.toString() ?? '';
          if (table.isEmpty) continue;
          final columns = await database.rawQuery(
            'PRAGMA table_info(' + _quoteIdentifier(table) + ')',
          );

          final textColumns = <String>[];
          for (final column in columns) {
            final columnName = column['name']?.toString() ?? '';
            final type = column['type']?.toString().toUpperCase() ?? '';
            if (columnName.isEmpty) continue;
            final likelyText = RegExp(
              r'(nass|text|body|content|matn|txt|book|page|arabic|النص|المتن|المحتوى)',
              caseSensitive: false,
            ).hasMatch(columnName);
            final textType = type.contains('TEXT') ||
                type.contains('CHAR') ||
                type.contains('CLOB');
            if (likelyText || textType) textColumns.add(columnName);
          }

          if (textColumns.isEmpty) continue;
          final ranked = textColumns.toList()
            ..sort((a, b) => _columnRank(b).compareTo(_columnRank(a)));
          final selected = ranked.take(4).toList();
          final names = columns
              .map((item) => item['name']?.toString() ?? '')
              .toSet();
          final titleColumn = _firstColumn(
            names,
            r'(title|book.?name|name|اسم.?الكتاب|عنوان)',
          );
          final pageColumn = _firstColumn(
            names,
            r'(page.?no|page.?number|page|safha|رقم.?الصفحة|الصفحة|ص)',
          );

          specs.add(_SqliteTableSpec(
            databasePath: entity.path,
            databaseName: p.basename(entity.path),
            table: table,
            textColumns: selected,
            titleColumn: titleColumn,
            pageColumn: pageColumn,
          ));
        }
      } catch (_) {
        // Continue scanning the rest of the extracted archive.
      } finally {
        await database?.close();
      }
    }
    return specs;
  }

  static Future<bool> _hasSqliteHeader(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final bytes = await handle.read(16);
      return ascii.decode(bytes, allowInvalid: true).startsWith('SQLite format 3');
    } catch (_) {
      return false;
    } finally {
      await handle?.close();
    }
  }

  static String _quoteIdentifier(String value) =>
      '"' + value.replaceAll('"', '""') + '"';

  static String _normalizedSqlColumn(String column) {
    var expression = 'CAST(' + _quoteIdentifier(column) + ' AS TEXT)';
    const marks = [
      'َ', 'ً', 'ُ', 'ٌ', 'ِ', 'ٍ', 'ْ', 'ّ', 'ٰ',
      'ٖ', 'ٗ', '٘', 'ٙ', 'ٚ', 'ٛ', 'ٜ', 'ٝ', 'ٞ',
      'ٟ', 'ۖ', 'ۗ', 'ۘ', 'ۙ', 'ۚ', 'ۛ', 'ۜ', '۞',
      '۟', '۠', 'ۡ', 'ۢ', 'ۣ', 'ۤ', 'ۥ', 'ۦ', 'ۧ',
      'ۨ', '۩', '۪', '۫', '۬', 'ۭ',
    ];
    for (final mark in marks) {
      expression = 'REPLACE(' + expression + ', \'' + mark + '\', \'\')';
    }
    return expression;
  }

  static String _normalize(String value) {
    return value
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? _firstColumn(Set<String> names, String pattern) {
    final matcher = RegExp(pattern, caseSensitive: false);
    for (final name in names) {
      if (matcher.hasMatch(name)) return name;
    }
    return null;
  }

  static int _columnRank(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('nass') || lower.contains('matn') || lower == 'text') {
      return 100;
    }
    if (lower.contains('content') || lower.contains('body')) return 80;
    if (lower.contains('page') || lower.contains('txt')) return 50;
    return 10;
  }

  static String? _stringValue(Map<String, Object?> row, String? column) {
    if (column == null) return null;
    final value = row[column];
    return value?.toString();
  }

  static String _bestText(Map<String, Object?> row, List<String> columns) {
    var best = '';
    for (final column in columns) {
      final value = row[column];
      if (value == null) continue;
      final text = value.toString();
      if (text.length > best.length) best = text;
    }
    return best;
  }

  static String _cleanText(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// On-device GGUF inference using llama.cpp. The model remains inside the
/// application's private support directory and is never uploaded to Cloudflare.
class OfflineModelService {
  OfflineModelService._() {
    _controller = llama.LlamaController();
  }

  static final OfflineModelService instance = OfflineModelService._();

  static const modelName = 'Qwen3-1.7B-Q4_K_M';
  static const modelFileName = 'qwen3-1.7b-q4_k_m.gguf';
  static const modelSizeLabel = '1.28 GB';
  static const modelUrl =
      'https://huggingface.co/ggml-org/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf?download=true';

  late llama.LlamaController _controller;
  bool _loaded = false;

  Stream<double> get loadProgress => _controller.loadProgress;

  Future<Directory> _modelDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'muslim', 'models'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> get _modelFile async =>
      File(p.join((await _modelDirectory()).path, modelFileName));

  Future<bool> get isDownloaded async => (await _modelFile).exists();

  Future<bool> get isLoaded async {
    try {
      _loaded = await _controller.isModelLoaded();
    } catch (_) {
      _loaded = false;
    }
    return _loaded;
  }

  Future<void> download({
    void Function(double progress)? onProgress,
  }) async {
    final directory = await _modelDirectory();
    final task = DownloadTask(
      url: modelUrl,
      filename: modelFileName,
      baseDirectory: BaseDirectory.applicationSupport,
      directory: 'muslim/models',
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 5,
      displayName: 'تنزيل نموذج مسلم المحلي',
      metaData: 'qwen3-1.7b-gguf',
    );

    final result = await FileDownloader().download(
      task,
      onProgress: (progress) => onProgress?.call(progress),
    );
    if (result.status != TaskStatus.complete) {
      throw OfflineAssetException(
        'لم يكتمل تنزيل النموذج (' + result.status.name + '). تحقق من الاتصال والمساحة المتاحة ثم أعد المحاولة.',
      );
    }

    final file = File(p.join(directory.path, modelFileName));
    if (!await file.exists() || await file.length() < 500 * 1024 * 1024) {
      throw const OfflineAssetException(
        'ملف النموذج أصغر من الحجم المتوقع، أعد تنزيله.',
      );
    }

    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final magic = ascii.decode(await handle.read(4), allowInvalid: true);
      if (magic != 'GGUF') {
        await file.delete();
        throw const OfflineAssetException(
          'الملف الذي نُزّل ليس نموذج GGUF صالحاً.',
        );
      }
    } finally {
      await handle?.close();
    }
  }

  Future<void> load() async {
    if (!Platform.isAndroid) {
      throw const OfflineAssetException(
        'تشغيل النموذج المحلي متاح في نسخة Android الحالية فقط.',
      );
    }

    final file = await _modelFile;
    if (!await file.exists()) {
      throw const OfflineAssetException('نزّل النموذج المحلي أولاً.');
    }
    if (await isLoaded) return;

    final gpu = await _controller.detectGpu();
    await _controller.loadModel(
      modelPath: file.path,
      threads: 4,
      contextSize: 2048,
      gpuLayers: gpu.recommendedGpuLayers,
    );

    _loaded = await _controller.isModelLoaded();
    if (!_loaded) {
      throw const OfflineAssetException(
        'تعذر تحميل النموذج إلى الذاكرة. قد لا تتوفر ذاكرة كافية على هذا الجهاز.',
      );
    }
  }

  Stream<String> generate({
    required String question,
    required List<OfflineLibraryHit> references,
    List<Map<String, String>> history = const [],
  }) async* {
    if (!await isLoaded) {
      throw const OfflineAssetException(
        'النموذج المحلي غير محمّل في الذاكرة. افتح صفحة المكتبة واضغط تشغيل النموذج.',
      );
    }

    final context = references.isEmpty
        ? 'لم يتم العثور على مقاطع من المكتبة المحلية لهذا السؤال.'
        : references
            .map((hit) => '[' + hit.citationLabel + ']\n' +
                hit.text.substring(0, hit.text.length.clamp(0, 1600).toInt()))
            .join('\n\n---\n\n');

    final messages = <llama.ChatMessage>[
      llama.ChatMessage(
        role: 'system',
        content: 'أنت مساعد مسلم يعمل محلياً دون اتصال بالإنترنت. '
            'أجب بالعربية الواضحة وبأسلوب دقيق ومحترم. '
            'عند ورود مقاطع من المكتبة الشاملة، اعتمد عليها أولاً، '
            'وانسب كل نقل إلى عنوانه وصفحته كما وردا. '
            'لا تخترع أحاديث أو آيات أو أسماء كتب أو أرقام صفحات. '
            'إذا لم تكن المقاطع كافية لإثبات حكم شرعي فصرّح بأن الدليل المحلي غير كافٍ، '
            'واطلب الرجوع إلى عالم مؤهل. لا تدّع أنك فتوى أو أنك تتصل بالإنترنت.',
      ),
      for (final item in history.take(6))
        if (item['role'] == 'user' || item['role'] == 'assistant')
          llama.ChatMessage(
            role: item['role']!,
            content: item['content'] ?? '',
          ),
      llama.ChatMessage(
        role: 'user',
        content: 'السؤال:\n' + question + '\n\n'
            'مقاطع المكتبة الشاملة المحلية:\n' + context + '\n\n'
            'اكتب إجابة موجزة موثقة بقدر ما تسمح به المقاطع. '
            'إن لم توجد إحالة صريحة فلا تنسب قولاً إلى مصدر.',
      ),
    ];

    yield* _controller.generateChat(
      messages: messages,
      maxTokens: 512,
      temperature: 0.35,
      topP: 0.85,
      topK: 30,
      repeatPenalty: 1.12,
    );
  }

  Future<void> unload() async {
    if (_loaded) {
      await _controller.dispose();
      _controller = llama.LlamaController();
      _loaded = false;
    }
  }

  Future<void> deleteModel() async {
    await unload();
    final file = await _modelFile;
    if (await file.exists()) await file.delete();
  }
}
