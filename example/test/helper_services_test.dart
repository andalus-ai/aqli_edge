import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/models/model_file_helpers.dart';
import 'package:aqli_edge_example/src/models/model_uri.dart' as model_uri;
import 'package:aqli_edge_example/src/services/activity_logs.dart';
import 'package:aqli_edge_example/src/services/chat_defaults.dart';
import 'package:aqli_edge_example/src/services/chat_messages.dart';
import 'package:aqli_edge_example/src/services/download_directories.dart';
import 'package:aqli_edge_example/src/services/file_picker_type_groups.dart';
import 'package:aqli_edge_example/src/services/aqli_edge_directory.dart';
import 'package:aqli_edge_example/src/services/hugging_face_repositories.dart';
import 'package:aqli_edge_example/src/services/import_path_helpers.dart';
import 'package:aqli_edge_example/src/services/kaggle_models.dart';
import 'package:aqli_edge_example/src/services/local_file_path_helpers.dart';
import 'package:aqli_edge_example/src/services/local_media_path_state.dart';
import 'package:aqli_edge_example/src/services/local_model_files.dart';
import 'package:aqli_edge_example/src/services/media_import_cache.dart';
import 'package:aqli_edge_example/src/services/model_library.dart';
import 'package:aqli_edge_example/src/services/model_paths.dart';
import 'package:aqli_edge_example/src/services/remote_model_manifest.dart';
import 'package:aqli_edge_example/src/services/remote_model_sources.dart';
import 'package:aqli_edge_example/src/services/status_messages.dart';
import 'package:aqli_edge_example/src/services/stt_audio_files.dart';
import 'package:aqli_edge_example/src/services/tts_audio_files.dart';
import 'package:aqli_edge_example/src/services/vision_image_files.dart';
import 'package:path/path.dart' as p;

void main() {
  group('model uri helpers', () {
    test('normalizes memory model defaults and file-backed paths', () {
      expect(
        model_uri.normalizedModelUriOrDefault('   '),
        model_uri.defaultMemoryModelPath,
      );
      expect(
        model_uri.normalizedModelUriOrDefault(' /tmp/model.onnx '),
        '/tmp/model.onnx',
      );
      expect(model_uri.isMemoryModelPath(''), isTrue);
      expect(
        model_uri.isMemoryModelPath(model_uri.defaultMemoryModelPath),
        isTrue,
      );
      expect(model_uri.isFileBackedModelPath('/tmp/model.litertlm'), isTrue);
      expect(
        model_uri.isFileBackedModelPath(model_uri.defaultMemoryModelPath),
        isFalse,
      );
    });
  });

  group('model file helpers', () {
    test('encodes repository paths for Hugging Face URLs', () {
      expect(
        repositoryPathForUrl(' litert-community / functiongemma mobile '),
        'litert-community/functiongemma%20mobile',
      );
    });

    test('orders mobile model files before sidecar files', () {
      final files = [
        'README.md',
        'tokenizer.json',
        'model.onnx',
        'mobile_actions_q8_ekv1024.litertlm',
        'notes.txt',
      ]..sort(compareRepositoryFiles);

      expect(files.first, 'mobile_actions_q8_ekv1024.litertlm');
      expect(files[1], 'model.onnx');
      expect(files[2], 'tokenizer.json');
      expect(files.last, 'notes.txt');
    });

    test('selects safe mobile repository artifacts for download', () {
      final files = [
        'README.md',
        'models/mobile.litertlm',
        'models/mobile.litertlm',
        'nested/model.onnx',
        'config.json',
        'labels.txt',
        'docs/guide.md',
        'notes.txt',
        '../secret.onnx',
        '/tmp/absolute.litertlm',
      ];
      final plan = mobileRepositoryDownloadPlan(files);

      expect(plan.files, [
        'models/mobile.litertlm',
        'nested/model.onnx',
        'config.json',
        'labels.txt',
      ]);
      expect(plan.modelFiles, ['models/mobile.litertlm', 'nested/model.onnx']);
      expect(plan.sidecarFiles, ['config.json', 'labels.txt']);
      expect(plan.unsafeFiles, ['../secret.onnx', '/tmp/absolute.litertlm']);
      expect(plan.ignoredFileCount, 3);
      expect(plan.duplicateFileCount, 1);
      expect(plan.hasModelArtifacts, isTrue);
      expect(mobileRepositoryDownloadFiles(files), plan.files);
      expect(
        mobileRepositoryDownloadPlanLogLines(
          repositoryFileCount: files.length,
          plan: plan,
        ),
        [
          'Skipped unsafe repository path: ../secret.onnx',
          'Skipped unsafe repository path: /tmp/absolute.litertlm',
          'Found 10 repository files; downloading 2 model artifacts and 2 sidecars',
          'Skipped 3 non-mobile repository files',
          'Skipped 1 duplicate repository file',
        ],
      );
    });

    test('detects sidecar-only repository download plans', () {
      final plan = mobileRepositoryDownloadPlan([
        'tokenizer.json',
        'config.json',
        'README.md',
      ]);

      expect(plan.files, ['config.json', 'tokenizer.json']);
      expect(plan.modelFiles, isEmpty);
      expect(plan.sidecarFiles, ['config.json', 'tokenizer.json']);
      expect(plan.ignoredFileCount, 1);
      expect(plan.hasModelArtifacts, isFalse);
      expect(
        mobileRepositoryDownloadPlanSummary(repositoryFileCount: 3, plan: plan),
        'Found 3 repository files; downloading 0 model artifacts and 2 sidecars',
      );
    });

    test('filters mobile repository plans by selected format', () {
      final files = [
        'mobile.litertlm',
        'mobile.task',
        'speech.onnx',
        'tokenizer.json',
        'README.md',
      ];

      final litert = mobileRepositoryDownloadPlan(
        files,
        preferredExtensions: litertMobileModelExtensions,
      );
      final onnx = mobileRepositoryDownloadPlan(
        files,
        preferredExtensions: onnxMobileModelExtensions,
      );

      expect(litert.modelFiles, ['mobile.litertlm', 'mobile.task']);
      expect(litert.sidecarFiles, ['tokenizer.json']);
      expect(litert.ignoredFileCount, 2);
      expect(onnx.modelFiles, ['speech.onnx']);
      expect(onnx.sidecarFiles, ['tokenizer.json']);
      expect(onnx.ignoredFileCount, 3);
    });

    test('maps selected model formats to download extensions', () {
      expect(
        mobileModelExtensionsForFormat(AqliEdgeModelFormat.litert),
        litertMobileModelExtensions,
      );
      expect(
        mobileModelExtensionsForFormat(AqliEdgeModelFormat.onnx),
        onnxMobileModelExtensions,
      );
    });

    test('rejects absolute and parent-relative repository paths', () {
      expect(isSafeRelativePath('models/mobile.litertlm'), isTrue);
      expect(isSafeRelativePath('../mobile.litertlm'), isFalse);
      expect(isSafeRelativePath('models/../mobile.litertlm'), isFalse);
      expect(isSafeRelativePath('/tmp/mobile.litertlm'), isFalse);
    });

    test('resolves directories to the preferred mobile model file', () async {
      final dir = await Directory.systemTemp.createTemp('aqli_edge_models_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      await File(p.join(dir.path, 'model.onnx')).writeAsString('onnx');
      await File(p.join(dir.path, 'tokenizer.json')).writeAsString('{}');
      await File(p.join(dir.path, 'model.litertlm')).writeAsString('litert');

      final resolved = await resolveMobileModelPath(dir.path);

      expect(p.basename(resolved), 'model.litertlm');
      expect(
        p.basename(
          (await findPrimaryMobileModelFile(
            dir,
            preferredExtensions: onnxMobileModelExtensions,
          ))!.path,
        ),
        'model.onnx',
      );
    });

    test('compacts response bodies and formats byte counts', () {
      expect(compactBody('hello\n   world'), 'hello world');
      expect(compactBody('abcdefghij', maxLength: 8), 'abcde...');
      expect(formatByteCount(0), '0 B');
      expect(formatByteCount(1536), '1.5 KB');
    });
  });

  group('aqli edge directory', () {
    test('resolves AQLI_EDGE_DIR from dart defines or environment', () {
      expect(
        configuredAqliEdgeDirectoryPath(
          dartDefinedPath: ' /models/from-define ',
          environment: {aqliEdgeDirectoryEnvironmentKey: '/models/from-env'},
        ),
        '/models/from-define',
      );
      expect(
        configuredAqliEdgeDirectoryPath(
          dartDefinedPath: '',
          environment: {aqliEdgeDirectoryEnvironmentKey: ' /models/from-env '},
        ),
        '/models/from-env',
      );
      expect(
        configuredAqliEdgeDirectoryPath(
          dartDefinedPath: '',
          environment: const {},
        ),
        isNull,
      );
      expect(
        effectiveAqliEdgeDirectoryPath(
          selectedPath: ' /models/from-picker ',
          configuredPath: '/models/from-env',
        ),
        '/models/from-picker',
      );
      expect(
        effectiveAqliEdgeDirectoryPath(
          selectedPath: '',
          configuredPath: ' /models/from-env ',
        ),
        '/models/from-env',
      );
    });

    test('scans configured edge directory for mobile model files', () async {
      final dir = await Directory.systemTemp.createTemp('aqli_edge_dir_scan_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      await File(p.join(dir.path, 'root.onnx')).writeAsString('onnx');
      final nested = Directory(p.join(dir.path, 'models', 'litert'));
      await nested.create(recursive: true);
      await File(
        p.join(nested.path, 'mobile.litertlm'),
      ).writeAsString('litert');
      await File(p.join(nested.path, 'tokenizer.json')).writeAsString('{}');
      await Directory(p.join(dir.path, 'build')).create();
      await File(
        p.join(dir.path, 'build', 'ignored.onnx'),
      ).writeAsString('ignored');

      final scan = await scanConfiguredAqliEdgeDirectory(
        environment: {aqliEdgeDirectoryEnvironmentKey: dir.path},
      );

      expect(scan, isNotNull);
      expect(scan!.models.map((model) => model.label), [
        'models/litert/mobile.litertlm',
        'root.onnx',
      ]);
      expect(scan.models.first.format, AqliEdgeModelFormat.litert);
      expect(scan.models.last.format, AqliEdgeModelFormat.onnx);
      expect(scan.formatCounts, {
        AqliEdgeModelFormat.litert: 1,
        AqliEdgeModelFormat.onnx: 1,
      });
      expect(scan.formatSummary, '1 litert, 1 onnx');
      expect(scan.checkedFiles, 3);
      expect(scan.skippedDirectories, 1);
      expect(
        aqliEdgeDirectoryScanLogLine(scan),
        contains('AQLI_EDGE_DIR scan: 2 models (1 litert, 1 onnx)'),
      );
      expect(aqliEdgeDirectoryScanDetails(scan), 'No scan errors');
      expect(aqliEdgeDirectoryScannedAtLabel(null), isNull);
      expect(
        aqliEdgeDirectoryScannedAtLabel(DateTime.utc(2026, 6, 3, 1, 2, 3)),
        '2026-06-03T01:02:03.000Z',
      );
      final erroredScan = AqliEdgeDirectoryScanResult(
        root: dir,
        models: scan.models,
        checkedFiles: scan.checkedFiles,
        skippedDirectories: scan.skippedDirectories,
        errors: const [
          '/tmp/edge/private: Permission denied while reading directory',
          '/tmp/edge/locked: Operation not permitted',
        ],
      );
      expect(
        aqliEdgeDirectoryScanDetails(erroredScan, maxErrorChars: 24),
        '2 scan errors: /tmp/edge/private: Permi...; 1 more',
      );
      expect(
        aqliEdgeDirectoryStatus(configuredPath: dir.path),
        'Configured: ${dir.path}',
      );
      expect(
        aqliEdgeDirectoryStatus(
          configuredPath: '/models/from-env',
          selectedPath: dir.path,
        ),
        'Selected: ${dir.path}',
      );
      expect(
        aqliEdgeDirectoryStatus(configuredPath: dir.path, syncing: true),
        'Syncing: ${dir.path}',
      );
      expect(aqliEdgeDirectoryStatus(configuredPath: null), 'Not configured');
      expect(
        aqliEdgeDirectoryScanStatus(configuredPath: dir.path),
        'Not scanned',
      );
      expect(
        aqliEdgeDirectoryScanStatus(configuredPath: dir.path, scanning: true),
        'Scanning',
      );
      expect(
        aqliEdgeDirectoryScanStatus(configuredPath: null),
        'Not configured',
      );
      expect(
        scan.models.first.toModelLibraryEntry().provider,
        modelLibraryEdgeDirectoryProvider,
      );
    });

    test('selects latest edge directory model for empty startup state', () {
      final edgeLitertEntry = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/models/edge/mobile.litertlm',
        label: 'mobile.litertlm',
        provider: modelLibraryEdgeDirectoryProvider,
        updatedAt: DateTime.utc(2026, 6, 1, 12),
      );
      final edgeOnnxEntry = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/models/edge/tts.onnx',
        label: 'tts.onnx',
        provider: modelLibraryEdgeDirectoryProvider,
        updatedAt: DateTime.utc(2026, 6, 1, 11),
      );
      final localEntry = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/models/local/tts.onnx',
        label: 'tts.onnx',
        updatedAt: DateTime.utc(2026, 6, 1, 13),
      );
      final library = ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: [localEntry, edgeLitertEntry, edgeOnnxEntry],
        updatedAt: DateTime.utc(2026, 6, 1, 13),
      );
      final onnxOnlyLibrary = ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: [localEntry, edgeOnnxEntry],
        updatedAt: DateTime.utc(2026, 6, 1, 13),
      );

      expect(
        latestAqliEdgeDirectoryModelLibraryEntry(library),
        edgeLitertEntry,
      );
      expect(
        latestAqliEdgeDirectoryModelLibraryEntry(
          library,
          preferredFormat: AqliEdgeModelFormat.litert,
        ),
        edgeLitertEntry,
      );
      expect(
        latestAqliEdgeDirectoryModelLibraryEntry(
          library,
          preferredFormat: AqliEdgeModelFormat.onnx,
        ),
        edgeOnnxEntry,
      );
      expect(
        latestAqliEdgeDirectoryModelLibraryEntry(
          onnxOnlyLibrary,
          preferredFormat: AqliEdgeModelFormat.litert,
        ),
        edgeOnnxEntry,
      );
      expect(
        latestAqliEdgeDirectoryModelLibraryEntry(
          onnxOnlyLibrary,
          preferredFormat: AqliEdgeModelFormat.litert,
          fallbackToAnyFormat: false,
        ),
        isNull,
      );
      expect(
        aqliEdgeDirectoryStartupSelection(
          library: library,
          hasCurrentModel: false,
          preferredFormat: AqliEdgeModelFormat.onnx,
        ),
        edgeOnnxEntry,
      );
      expect(
        aqliEdgeDirectoryAutoSelection(
          library: library,
          hasCurrentModel: false,
          preferredFormat: AqliEdgeModelFormat.litert,
        ),
        edgeLitertEntry,
      );
      expect(
        aqliEdgeDirectoryAutoSelection(
          library: library,
          hasCurrentModel: true,
          preferredFormat: AqliEdgeModelFormat.onnx,
        ),
        isNull,
      );
      expect(
        aqliEdgeDirectoryStartupSelection(
          library: library,
          hasCurrentModel: true,
          preferredFormat: AqliEdgeModelFormat.litert,
        ),
        isNull,
      );
      expect(
        aqliEdgeDirectoryStartupSelectedLogLine(edgeLitertEntry),
        'AQLI_EDGE_DIR startup model selected: mobile.litertlm',
      );
      expect(
        aqliEdgeDirectoryFormatSelectedLogLine(edgeOnnxEntry),
        'AQLI_EDGE_DIR onnx model selected: tts.onnx',
      );
      expect(
        aqliEdgeDirectoryFormatSelectionMissLogLine(AqliEdgeModelFormat.litert),
        'No saved AQLI_EDGE_DIR litert model available',
      );
    });

    test(
      'syncs configured edge directory models into library status',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_dir_sync_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        await File(p.join(dir.path, 'mobile.litertlm')).writeAsString('litert');
        final root = modelLibraryRootDirectory(dir);
        final library = ModelLibrary.empty(updatedAt: DateTime.utc(2026, 6, 1));

        final result = await syncConfiguredAqliEdgeDirectoryModelLibrary(
          rootDir: root,
          library: library,
          environment: {aqliEdgeDirectoryEnvironmentKey: dir.path},
        );

        expect(result, isNotNull);
        expect(result!.scan.models, hasLength(1));
        expect(result.merge, isNotNull);
        expect(result.library.entries.single.provider, 'AQLI_EDGE_DIR');
        expect(
          aqliEdgeDirectoryLibrarySyncStatus(result),
          '1 mobile model (1 litert); 1 added, 0 updated',
        );
        expect(
          aqliEdgeDirectoryLibrarySyncStatus(
            result,
            selectedEntry: result.library.entries.single,
          ),
          '1 mobile model (1 litert); selected mobile.litertlm',
        );
      },
    );

    test('writes and reads selected edge directory preferences', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_dir_preferences_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = modelLibraryRootDirectory(dir);
      final missing = await readAqliEdgeDirectoryPreferences(root);
      expect(missing.hasSelectedPath, isFalse);

      final file = await writeAqliEdgeDirectoryPreferences(
        rootDir: root,
        preferences: AqliEdgeDirectoryPreferences.selection(
          selectedPath: ' /models/edge ',
          updatedAt: DateTime.utc(2026, 6, 3, 4),
        ),
      );
      final restored = await readAqliEdgeDirectoryPreferences(root);

      expect(p.basename(file.path), aqliEdgeDirectoryPreferencesFilename);
      expect(restored.selectedPath, '/models/edge');
      expect(restored.updatedAt, DateTime.utc(2026, 6, 3, 4));

      await writeAqliEdgeDirectoryPreferences(
        rootDir: root,
        preferences: AqliEdgeDirectoryPreferences.empty(
          updatedAt: DateTime.utc(2026, 6, 3, 5),
        ),
      );
      final cleared = await readAqliEdgeDirectoryPreferences(root);

      expect(cleared.hasSelectedPath, isFalse);
      expect(cleared.updatedAt, DateTime.utc(2026, 6, 3, 5));
    });

    test('ignores unreadable edge directory preferences', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_bad_dir_preferences_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = modelLibraryRootDirectory(dir);
      await root.create(recursive: true);
      await File(
        p.join(root.path, aqliEdgeDirectoryPreferencesFilename),
      ).writeAsString('{not-json');

      final restored = await readAqliEdgeDirectoryPreferences(root);

      expect(restored.hasSelectedPath, isFalse);
    });
  });

  group('file picker type groups', () {
    test('declares reusable model, tokenizer, audio, and image filters', () {
      expect(mobileModelFileTypeGroups.single.label, 'Aqli mobile models');
      expect(mobileModelFileTypeGroups.single.extensions, [
        'litertlm',
        'litert',
        'tflite',
        'task',
        'onnx',
      ]);
      expect(tokenizerFileTypeGroups.single.label, 'Tokenizer JSON');
      expect(tokenizerFileTypeGroups.single.extensions, ['json']);
      expect(wavAudioFileTypeGroups.single.label, 'WAV audio');
      expect(wavAudioFileTypeGroups.single.extensions, ['wav']);
      expect(textFileTypeGroups.single.label, 'Text files');
      expect(textFileTypeGroups.single.extensions, ['txt']);
      expect(sttAudioFileTypeGroups.single.label, 'Speech audio');
      expect(sttAudioFileTypeGroups.single.extensions, [
        'wav',
        'mp3',
        'm4a',
        'aac',
        'flac',
        'ogg',
        'webm',
        'opus',
      ]);
      expect(visionImageFileTypeGroups.single.label, 'Vision image');
      expect(visionImageFileTypeGroups.single.extensions, [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'bmp',
        'gif',
        'heic',
        'heif',
        'tif',
        'tiff',
      ]);
    });
  });

  group('chat defaults', () {
    test('declares startup prompt, voice, and token count', () {
      expect(
        defaultPromptText,
        'Summarize what this mobile edge model can do.',
      );
      expect(defaultTtsVoice, 'en female');
      expect(defaultMaxGeneratedTokens, 4);
    });
  });

  group('local file path helpers', () {
    test('normalizes file urls and expands home-relative paths', () {
      expect(
        normalizedLocalFilePath(' file:///tmp/hello%20edge.wav '),
        '/tmp/hello edge.wav',
      );
      expect(normalizedLocalFilePath('   '), '');
      expect(normalizedLocalFilePath('file:// bad'), 'file:// bad');
      expect(
        expandedLocalFilePath('~/voice.wav', homeDirectory: '/Users/tester'),
        '/Users/tester/voice.wav',
      );
      expect(
        expandedLocalFilePath('~', homeDirectory: '/Users/tester'),
        '/Users/tester',
      );
      expect(
        expandedLocalFilePath('~/voice.wav', homeDirectory: '~'),
        '~/voice.wav',
      );
    });
  });

  group('local media path state', () {
    test('validates required file inputs and sandbox readiness', () {
      expect(
        validateLocalMediaPath(
          requiredForRun: false,
          mediaPath: '',
          supportedExtensions: const ['wav'],
        ).issue,
        LocalMediaPathIssue.notRequired,
      );
      expect(
        validateLocalMediaPath(
          requiredForRun: true,
          mediaPath: '',
          supportedExtensions: const ['wav'],
        ).issue,
        LocalMediaPathIssue.noSelection,
      );
      expect(
        validateLocalMediaPath(
          requiredForRun: true,
          mediaPath: '/tmp/notes.txt',
          supportedExtensions: const ['wav'],
          fileExists: (_) => true,
          directoryExists: (_) => false,
        ).issue,
        LocalMediaPathIssue.unsupportedExtension,
      );
      expect(
        validateLocalMediaPath(
          requiredForRun: true,
          mediaPath: '/tmp/audio.wav',
          supportedExtensions: const ['wav'],
          fileExists: (_) => false,
          directoryExists: (_) => false,
        ).issue,
        LocalMediaPathIssue.missingFile,
      );

      final ready = validateLocalMediaPath(
        requiredForRun: true,
        mediaPath: '/tmp/cache/audio.wav',
        supportedExtensions: const ['wav'],
        importRootPath: '/tmp/cache',
        fileExists: (_) => true,
        directoryExists: (_) => false,
        fileLength: (_) => 1536,
      );
      expect(ready.issue, LocalMediaPathIssue.none);
      expect(ready.fileSizeBytes, 1536);
      expect(ready.readyInAppSandbox, isTrue);
      expect(ready.willImportForNative, isFalse);
    });
  });

  group('import path helpers', () {
    test('sanitizes names, hashes import folders, and checks roots', () {
      final first = safeImportDirectoryName(
        '/tmp/first/Voice memo!.wav',
        fallbackName: 'media',
        includeStableHash: true,
      );
      final second = safeImportDirectoryName(
        '/tmp/second/Voice memo!.wav',
        fallbackName: 'media',
        includeStableHash: true,
      );

      expect(first, startsWith('Voice_memo_'));
      expect(second, startsWith('Voice_memo_'));
      expect(first, isNot(second));
      expect(
        safeImportFilename('/tmp/Voice memo!.wav', fallbackName: 'media'),
        'Voice_memo_.wav',
      );
      expect(safeImportDirectoryName('/tmp/@@@', fallbackName: 'media'), '_');
      expect(
        isPathInsideDirectory(
          path: '/tmp/root/file.wav',
          directoryPath: '/tmp/root',
        ),
        isTrue,
      );
      expect(
        isPathInsideDirectory(
          path: '/tmp/rooted/file.wav',
          directoryPath: '/tmp/root',
        ),
        isFalse,
      );
    });
  });

  group('media import cache', () {
    test(
      'inspects and prunes old entries while preserving the active file',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'aqli_edge_media_cache_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final old = await _writeMediaCacheEntry(
          tempDir,
          directoryName: 'old',
          filename: 'input.bin',
          bytes: [1],
          modified: DateTime.utc(2024),
        );
        final middle = await _writeMediaCacheEntry(
          tempDir,
          directoryName: 'middle',
          filename: 'input.bin',
          bytes: [2, 3],
          modified: DateTime.utc(2025),
        );
        final newest = await _writeMediaCacheEntry(
          tempDir,
          directoryName: 'newest',
          filename: 'input.bin',
          bytes: [4, 5, 6],
          modified: DateTime.utc(2026),
        );

        final summary = await inspectMediaImportCache(
          importRoot: tempDir,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(summary.totalEntries, 3);
        expect(summary.activeEntries, 2);
        expect(summary.oldEntries, 1);
        expect(summary.totalBytes, 6);
        expect(summary.oldBytes, 2);
        expect(summary.hasOldEntries, isTrue);

        final result = await pruneMediaImportCache(
          importRoot: tempDir,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(result.totalEntries, 3);
        expect(result.keptEntries, 2);
        expect(result.removedEntries, 1);
        expect(result.removedBytes, 2);
        expect(await old.exists(), isTrue);
        expect(await newest.exists(), isTrue);
        expect(await middle.exists(), isFalse);

        final cleanedSummary = await inspectMediaImportCache(
          importRoot: tempDir,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(cleanedSummary.hasOldEntries, isFalse);
        expect(cleanedSummary.totalBytes, 4);
      },
    );
  });

  group('local model files', () {
    test('sanitizes imported model paths', () {
      expect(
        safeImportedModelDirectoryName('/tmp/gemma 4/E2B!.litertlm'),
        'E2B_',
      );
      expect(
        safeImportedFilename('/tmp/gemma 4/E2B!.litertlm'),
        'E2B_.litertlm',
      );
    });

    test('copies files once and reuses same-size cached imports', () async {
      final dir = await Directory.systemTemp.createTemp('aqli_edge_copy_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final source = File(p.join(dir.path, 'source.litertlm'));
      final target = File(p.join(dir.path, 'cache', 'source.litertlm'));
      await source.writeAsString('model-bytes');

      final logs = <String>[];
      final first = await copyLocalFileIfNeeded(
        source,
        target,
        label: 'model',
        onLog: logs.add,
      );
      final second = await copyLocalFileIfNeeded(
        source,
        target,
        label: 'model',
        onLog: logs.add,
      );

      expect(first.cached, isFalse);
      expect(second.cached, isTrue);
      expect(await target.readAsString(), 'model-bytes');
      expect(logs.any((log) => log.startsWith('Imported model:')), isTrue);
      expect(
        logs.any((log) => log.startsWith('Using cached imported model:')),
        isTrue,
      );
    });

    test(
      'imports local model for native runtime with manifest metadata',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_model_native_import_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final source = File(p.join(dir.path, 'Gemma Edge!.litertlm'));
        final importRoot = Directory(p.join(dir.path, 'app_support'));
        await source.writeAsString('model-bytes');

        final logs = <String>[];
        final first = await importLocalModelFileForNative(
          source: source,
          importRoot: importRoot,
          onLog: logs.add,
        );
        final second = await importLocalModelFileForNative(
          source: source,
          importRoot: importRoot,
          onLog: logs.add,
        );
        final manifest = await readLocalModelImportManifest(first.file);

        expect(first.imported.cached, isFalse);
        expect(second.imported.cached, isTrue);
        expect(first.file.path, second.file.path);
        expect(
          first.file.path,
          importedLocalModelTarget(
            importRoot: importRoot,
            sourcePath: source.path,
          ).path,
        );
        expect(first.metadata.importedPath, first.file.path);
        expect(first.metadata.originalPath, source.path);
        expect(first.metadata.bytes, 11);
        expect(first.metadata.cached, isFalse);
        expect(first.metadata.modelFormat, 'litert');
        expect(second.metadata.cached, isTrue);
        expect(manifest?.importedPath, first.file.path);
        expect(manifest?.originalPath, source.path);
        expect(manifest?.modelFormat, 'litert');
        expect(await first.file.readAsString(), 'model-bytes');
        expect(logs.any((log) => log.startsWith('Imported model:')), isTrue);
        expect(
          logs.any((log) => log.startsWith('Using cached imported model:')),
          isTrue,
        );
        expect(
          logs.any(
            (log) => log.startsWith('Local model import manifest written:'),
          ),
          isTrue,
        );
      },
    );

    test('recopies same-size imports when the source is newer', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_copy_newer_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final source = File(p.join(dir.path, 'source.litertlm'));
      final target = File(p.join(dir.path, 'cache', 'source.litertlm'));
      await source.writeAsString('model-one');

      final first = await copyLocalFileIfNeeded(source, target, label: 'model');
      await source.writeAsString('model-two');
      await source.setLastModified(
        (await target.lastModified()).add(const Duration(seconds: 2)),
      );
      final second = await copyLocalFileIfNeeded(
        source,
        target,
        label: 'model',
      );

      expect(first.cached, isFalse);
      expect(second.cached, isFalse);
      expect(await target.readAsString(), 'model-two');
      expect(
        (await target.lastModified())
            .difference(await source.lastModified())
            .abs(),
        lessThanOrEqualTo(const Duration(seconds: 1)),
      );
    });

    test('writes and reads local model import manifests', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_import_manifest_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final importedModel = File(p.join(dir.path, 'cache', 'model.litertlm'));
      await importedModel.parent.create(recursive: true);
      await importedModel.writeAsString('model');
      final importedAt = DateTime.utc(2026, 6, 3, 2, 1);
      final metadata = LocalModelImportMetadata(
        importedPath: '/old/location/model.litertlm',
        originalPath: '/Users/aba/Downloads/model.litertlm',
        bytes: 4096,
        cached: false,
        modelFormat: 'litert',
      );

      final manifest = await writeLocalModelImportManifest(
        importedModel: importedModel,
        metadata: metadata,
        importedAt: importedAt,
      );
      final restored = await readLocalModelImportManifest(importedModel);

      expect(p.basename(manifest.path), localModelImportManifestFilename);
      expect(await manifest.exists(), isTrue);
      expect(restored?.importedPath, importedModel.path);
      expect(restored?.originalPath, '/Users/aba/Downloads/model.litertlm');
      expect(restored?.bytes, 4096);
      expect(restored?.cached, isFalse);
      expect(restored?.modelFormat, 'litert');
      expect(restored?.importedAt, importedAt);
      expect(
        selectedLocalModelImportDetails(
          selectedEntry: null,
          metadata: restored,
        ),
        'Imported from model.litertlm, 4.0 KB',
      );
      expect(
        selectedLocalModelImportDetails(
          selectedEntry: null,
          metadata: restored?.copyWith(cached: true),
        ),
        'Imported from model.litertlm, 4.0 KB, cached',
      );
    });

    test('ignores unreadable local model import manifests', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_bad_import_manifest_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final importedModel = File(p.join(dir.path, 'cache', 'model.onnx'));
      await importedModel.parent.create(recursive: true);
      await importedModel.writeAsString('model');
      await localModelImportManifestFile(
        importedModel,
      ).writeAsString('{not-json');

      expect(await readLocalModelImportManifest(importedModel), isNull);
    });

    test('prunes orphaned local model import cache entries safely', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_import_cleanup_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final importRoot = Directory(p.join(dir.path, 'local_models'));
      final keep = await _writeLocalModelImportCacheEntry(
        importRoot,
        directoryName: 'keep',
        filename: 'keep.litertlm',
        bytes: [1, 2, 3],
      );
      final drop = await _writeLocalModelImportCacheEntry(
        importRoot,
        directoryName: 'drop',
        filename: 'drop.litertlm',
        bytes: [4, 5],
      );
      final manual = File(p.join(importRoot.path, 'manual', 'manual.litertlm'));
      await manual.parent.create(recursive: true);
      await manual.writeAsBytes([6]);
      final dropBytes = await _testDirectoryByteCount(drop.parent);
      final totalBytes = await _testDirectoryByteCount(importRoot);

      expect(localModelImportRootDirectoryName, 'local_models');
      expect(
        localModelImportRootDirectory(Directory('/app/support')).path,
        p.join('/app/support', 'aqli_edge', 'local_models'),
      );

      final summary = await inspectLocalModelImportCache(
        importRoot: importRoot,
        preservePaths: [keep.path],
      );

      expect(summary.totalEntries, 3);
      expect(summary.activeEntries, 1);
      expect(summary.orphanedEntries, 1);
      expect(summary.skippedEntries, 1);
      expect(summary.totalBytes, totalBytes);
      expect(summary.orphanedBytes, dropBytes);
      expect(
        localModelImportCacheSummaryStatus(summary),
        'Local import cache: 1 active, 1 orphaned, 1 skipped '
        '(${formatByteCount(totalBytes)})',
      );
      expect(canCleanLocalModelImports(null), isTrue);
      expect(canCleanLocalModelImports(summary), isTrue);
      expect(
        localModelImportCleanupTooltip(null),
        'Clean orphaned sandbox model imports',
      );
      expect(
        localModelImportCleanupTooltip(summary),
        'Clean 1 orphaned sandbox model import '
        '(${formatByteCount(dropBytes)})',
      );

      final logs = <String>[];
      final result = await pruneLocalModelImportCache(
        importRoot: importRoot,
        preservePaths: [keep.path],
        onLog: logs.add,
      );

      expect(result.totalEntries, 3);
      expect(result.preservedEntries, 1);
      expect(result.skippedEntries, 1);
      expect(result.removedEntries, 1);
      expect(result.removedBytes, dropBytes);
      expect(await keep.exists(), isTrue);
      expect(await manual.exists(), isTrue);
      expect(await drop.exists(), isFalse);
      expect(logs, [
        'Local model import cleanup removed 1 orphaned import '
            '(${formatByteCount(dropBytes)})',
      ]);
      final cleanedSummary = await inspectLocalModelImportCache(
        importRoot: importRoot,
        preservePaths: [keep.path],
      );
      expect(canCleanLocalModelImports(cleanedSummary), isFalse);
      expect(
        localModelImportCleanupTooltip(cleanedSummary),
        'No orphaned sandbox model imports',
      );
      expect(
        localModelImportRootUnavailableLogLine('permission denied'),
        'Local model import root unavailable: permission denied',
      );
    });

    test('collects local model import paths that should be preserved', () {
      final createdAt = DateTime.utc(2026);
      final savedEntry = ModelLibraryEntry(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/Users/aba/models/saved.litertlm',
        label: 'Saved local',
        originalPath: '/Users/aba/Downloads/original.litertlm',
        modelBytes: 2048,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      final paths = preservedLocalModelImportPaths(
        selectedModelPath: ' memory://demo ',
        typedModelPath: '/Users/aba/models/current.litertlm',
        savedModels: [
          savedEntry,
          ModelLibraryEntry(
            source: ModelSource.huggingFace,
            format: AqliEdgeModelFormat.litert,
            modelPath: '/Users/aba/models/remote.litertlm',
            label: 'Remote',
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
          ModelLibraryEntry(
            source: ModelSource.local,
            format: AqliEdgeModelFormat.onnx,
            modelPath: ' /Users/aba/models/saved.litertlm ',
            label: 'Duplicate local',
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        ],
      );

      expect(
        selectedLocalModelImportDetails(
          selectedEntry: savedEntry,
          metadata: const LocalModelImportMetadata(
            importedPath: '/cache/current.litertlm',
            originalPath: '/Users/aba/Downloads/current.litertlm',
            bytes: 4096,
            cached: true,
          ),
        ),
        'Imported from original.litertlm, 2 KB',
      );
      expect(paths, {
        p.normalize('/Users/aba/models/current.litertlm'),
        p.normalize('/Users/aba/models/saved.litertlm'),
      });
    });

    test('finds tokenizer beside the selected model first', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_same_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final model = File(p.join(dir.path, 'gemma-edge.litertlm'));
      final tokenizer = File(p.join(dir.path, 'tokenizer.json'));
      await model.writeAsString('model');
      await tokenizer.writeAsString('{}');

      expect((await findCompanionTokenizerFile(model))?.path, tokenizer.path);
    });

    test('normalizes Aqli tokenizer search hints', () {
      expect(aqliTokenizerSearchHints('/tmp/gemma-4-E2B-it.litertlm'), [
        'gemma-4-e2b-it',
      ]);
      expect(
        aqliTokenizerSearchHints(
          '/tmp/litert-community__functiongemma-270m-ft-mobile-actions/mobile_actions_q8_ekv1024.litertlm',
        ),
        ['mobile_actions_q8_ekv1024', 'functiongemma-270m-ft-mobile-actions'],
      );
      expect(aqliTokenizerSearchHints('/tmp/gemma-4-E2B-it-litert-lm.task'), [
        'gemma-4-e2b-it',
      ]);
    });

    test('finds Gemma tokenizer in the Aqli blob cache layout', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_aqli_cache_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = Directory(p.join(dir.path, 'blobs'));
      final sourceModel = File(
        p.join(root.path, 'uuid-cache-entry', 'gemma-4-E2B-it.litertlm'),
      );
      final tokenizer = File(
        p.join(
          root.path,
          'google',
          'gemma-4-e2b-it',
          'google__gemma-4-e2b-it',
          'tokenizer.json',
        ),
      );
      await sourceModel.parent.create(recursive: true);
      await sourceModel.writeAsString('model');
      await tokenizer.parent.create(recursive: true);
      await tokenizer.writeAsString('{}');

      final found = await findCompanionTokenizerFile(
        sourceModel,
        aqliModelRoots: [root],
      );

      expect(found?.path, tokenizer.path);
    });

    test('uses the Aqli model index to find a matching tokenizer', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_index_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final sourceModel = File(
        p.join(
          dir.path,
          'blobs',
          'uuid-litert-entry',
          'gemma-4-E2B-it.litertlm',
        ),
      );
      final safetensorDir = Directory(
        p.join(
          dir.path,
          'safetensors',
          'google',
          'gemma-4-E2B-it',
          'google__gemma-4-E2B-it',
        ),
      );
      final tokenizer = File(p.join(safetensorDir.path, 'tokenizer.json'));
      final indexFile = File(p.join(dir.path, 'index.json'));

      await sourceModel.parent.create(recursive: true);
      await sourceModel.writeAsString('model');
      await safetensorDir.create(recursive: true);
      await tokenizer.writeAsString('{}');
      await indexFile.writeAsString(
        jsonEncode([
          {
            'id': 'litert-community/gemma-4-E2B-it-litert-lm',
            'name': 'gemma-4-E2B-it-litert-lm',
            'format': 'litert',
            'path': sourceModel.parent.path,
          },
          {
            'id': 'google/gemma-4-E2B-it',
            'name': 'gemma-4-E2B-it',
            'format': 'safetensors',
            'path': safetensorDir.path,
          },
        ]),
      );

      final found = await findCompanionTokenizerFile(
        sourceModel,
        aqliModelRoots: const [],
        aqliModelIndexFiles: [indexFile],
      );

      expect(found?.path, tokenizer.path);
    });

    test('skips malformed Aqli indexes during tokenizer search', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_bad_index_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final sourceModel = File(
        p.join(dir.path, 'blobs', 'uuid', 'gemma-4-E2B-it.litertlm'),
      );
      final tokenizerDir = Directory(
        p.join(dir.path, 'cache', 'google__gemma-4-E2B-it'),
      );
      final tokenizer = File(p.join(tokenizerDir.path, 'tokenizer.json'));
      final badIndex = File(p.join(dir.path, 'bad-index.json'));
      final goodIndex = File(p.join(dir.path, 'good-index.json'));

      await sourceModel.parent.create(recursive: true);
      await sourceModel.writeAsString('model');
      await tokenizerDir.create(recursive: true);
      await tokenizer.writeAsString('{}');
      await badIndex.writeAsString('{not-json');
      await goodIndex.writeAsString(
        jsonEncode({
          'models': [
            {
              'id': 'google/gemma-4-E2B-it',
              'name': 'gemma-4-E2B-it',
              'blobPath': tokenizerDir.path,
            },
          ],
        }),
      );

      final found = await findCompanionTokenizerFile(
        sourceModel,
        aqliModelRoots: const [],
        aqliModelIndexFiles: [badIndex, goodIndex],
      );

      expect(found?.path, tokenizer.path);
    });

    test(
      'uses repository directory hints for mobile LiteRT artifacts',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_tokenizer_repo_hint_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final root = Directory(p.join(dir.path, 'blobs'));
        final sourceModel = File(
          p.join(
            dir.path,
            'downloads',
            'litert-community__functiongemma-270m-ft-mobile-actions',
            'mobile_actions_q8_ekv1024.litertlm',
          ),
        );
        final tokenizer = File(
          p.join(
            root.path,
            'litert-community',
            'functiongemma-270m-ft-mobile-actions',
            'tokenizer.json',
          ),
        );
        await sourceModel.parent.create(recursive: true);
        await sourceModel.writeAsString('model');
        await tokenizer.parent.create(recursive: true);
        await tokenizer.writeAsString('{}');

        final found = await findCompanionTokenizerFile(
          sourceModel,
          aqliModelRoots: [root],
        );

        expect(found?.path, tokenizer.path);
      },
    );

    test('reports an already imported tokenizer beside the model', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_imported_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final model = File(p.join(dir.path, 'model.litertlm'));
      final tokenizer = File(p.join(dir.path, 'tokenizer.json'));
      await model.writeAsString('model');
      await tokenizer.writeAsString('{}');

      final result = await importCompanionTokenizerIfAvailable(
        sourceModel: model,
        importedModel: model,
      );

      expect(result.outcome, CompanionTokenizerImportOutcome.alreadyImported);
      expect(result.ready, isTrue);
      expect(result.target.path, tokenizer.path);
      expect(result.source?.path, tokenizer.path);
      expect(
        companionTokenizerImportLogLine(result),
        'Using tokenizer already beside imported model: ${tokenizer.path}',
      );
      expect(companionTokenizerImportStatus(result), 'Ready: tokenizer.json');
      expect(
        companionTokenizerImportLogLines(result, sourceModelPath: model.path),
        ['Using tokenizer already beside imported model: ${tokenizer.path}'],
      );
    });

    test('imports a companion tokenizer into the model sandbox', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_import_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final sourceDir = Directory(p.join(dir.path, 'source'));
      final sandboxDir = Directory(p.join(dir.path, 'sandbox'));
      await sourceDir.create();
      await sandboxDir.create();
      final sourceModel = File(p.join(sourceDir.path, 'gemma-mobile.litertlm'));
      final importedModel = File(
        p.join(sandboxDir.path, 'gemma-mobile.litertlm'),
      );
      final tokenizer = File(p.join(sourceDir.path, 'tokenizer.json'));
      final tokenizerConfig = File(
        p.join(sourceDir.path, 'tokenizer_config.json'),
      );
      final generationConfig = File(
        p.join(sourceDir.path, 'generation_config.json'),
      );
      await sourceModel.writeAsString('model');
      await importedModel.writeAsString('model');
      await tokenizer.writeAsString('{"kind":"tokenizer"}');
      await tokenizerConfig.writeAsString('{"chat_template":"gemma"}');
      await generationConfig.writeAsString('{"eos_token_id":106}');

      final logs = <String>[];
      final result = await importCompanionTokenizerIfAvailable(
        sourceModel: sourceModel,
        importedModel: importedModel,
        onLog: logs.add,
      );

      expect(result.outcome, CompanionTokenizerImportOutcome.imported);
      expect(result.ready, isTrue);
      expect(result.source?.path, tokenizer.path);
      expect(result.copy?.cached, isFalse);
      expect(result.sidecars.where((sidecar) => sidecar.ready), hasLength(2));
      expect(await result.target.readAsString(), '{"kind":"tokenizer"}');
      expect(
        await File(
          p.join(sandboxDir.path, 'tokenizer_config.json'),
        ).readAsString(),
        '{"chat_template":"gemma"}',
      );
      expect(
        await File(
          p.join(sandboxDir.path, 'generation_config.json'),
        ).readAsString(),
        '{"eos_token_id":106}',
      );
      expect(
        companionTokenizerImportLogLine(result),
        'Tokenizer imported from ${tokenizer.path} to ${result.target.path}',
      );
      expect(companionTokenizerImportStatus(result), 'Ready: tokenizer.json');
      expect(
        companionModelSidecarImportLogLines(result.sidecars),
        contains(
          'Model sidecar imported tokenizer_config.json from '
          '${tokenizerConfig.path} to '
          '${p.join(sandboxDir.path, 'tokenizer_config.json')}',
        ),
      );
      expect(logs.any((log) => log.startsWith('Imported tokenizer:')), isTrue);
      expect(
        logs.any(
          (log) =>
              log.startsWith('Imported model sidecar tokenizer_config.json:'),
        ),
        isTrue,
      );
    });

    test('imports model sidecars even when tokenizer is missing', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_sidecar_without_tokenizer_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final sourceDir = Directory(p.join(dir.path, 'source'));
      final sandboxDir = Directory(p.join(dir.path, 'sandbox'));
      await sourceDir.create();
      await sandboxDir.create();
      final sourceModel = File(p.join(sourceDir.path, 'gemma-mobile.litertlm'));
      final importedModel = File(
        p.join(sandboxDir.path, 'gemma-mobile.litertlm'),
      );
      final generationConfig = File(
        p.join(sourceDir.path, 'generation_config.json'),
      );
      await sourceModel.writeAsString('model');
      await importedModel.writeAsString('model');
      await generationConfig.writeAsString('{"eos_token_id":106}');

      final result = await importCompanionTokenizerIfAvailable(
        sourceModel: sourceModel,
        importedModel: importedModel,
      );

      expect(result.outcome, CompanionTokenizerImportOutcome.missing);
      expect(result.ready, isFalse);
      expect(result.sidecars.where((sidecar) => sidecar.ready), hasLength(1));
      expect(companionTokenizerImportStatus(result), 'Autodetect unavailable');
      expect(
        companionTokenizerImportLogLines(
          result,
          sourceModelPath: sourceModel.path,
        ),
        contains(
          'No readable companion tokenizer.json found for '
          'gemma-mobile.litertlm; native preview can still run token ids, and '
          'the tokenizer button can import tokenizer.json when text decoding '
          'is needed',
        ),
      );
      expect(
        await File(
          p.join(sandboxDir.path, 'generation_config.json'),
        ).readAsString(),
        '{"eos_token_id":106}',
      );
      expect(
        companionModelSidecarImportLogLines(result.sidecars),
        contains(
          'Model sidecar imported generation_config.json from '
          '${generationConfig.path} to '
          '${p.join(sandboxDir.path, 'generation_config.json')}',
        ),
      );
    });

    test(
      'imports model and tokenizer sidecars from split directories',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_split_sidecar_import_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final sourceDir = Directory(p.join(dir.path, 'source'));
        final tokenizerDir = Directory(
          p.join(sourceDir.path, 'gemma-mobile', 'assets'),
        );
        final sandboxDir = Directory(p.join(dir.path, 'sandbox'));
        await sourceDir.create();
        await tokenizerDir.create(recursive: true);
        await sandboxDir.create();
        final sourceModel = File(
          p.join(sourceDir.path, 'gemma-mobile.litertlm'),
        );
        final importedModel = File(
          p.join(sandboxDir.path, 'gemma-mobile.litertlm'),
        );
        final generationConfig = File(
          p.join(sourceDir.path, 'generation_config.json'),
        );
        final tokenizer = File(p.join(tokenizerDir.path, 'tokenizer.json'));
        final tokenizerConfig = File(
          p.join(tokenizerDir.path, 'tokenizer_config.json'),
        );
        final specialTokens = File(
          p.join(tokenizerDir.path, 'special_tokens_map.json'),
        );
        await sourceModel.writeAsString('model');
        await importedModel.writeAsString('model');
        await generationConfig.writeAsString('{"eos_token_id":106}');
        await tokenizer.writeAsString('{"kind":"tokenizer"}');
        await tokenizerConfig.writeAsString('{"eos_token":"<eos>"}');
        await specialTokens.writeAsString('{"additional_special_tokens":[]}');

        final result = await importCompanionTokenizerIfAvailable(
          sourceModel: sourceModel,
          importedModel: importedModel,
        );

        expect(result.outcome, CompanionTokenizerImportOutcome.imported);
        expect(result.source?.path, tokenizer.path);
        expect(result.sidecars.where((sidecar) => sidecar.ready), hasLength(3));
        expect(
          await File(
            p.join(sandboxDir.path, 'generation_config.json'),
          ).readAsString(),
          '{"eos_token_id":106}',
        );
        expect(
          await File(
            p.join(sandboxDir.path, 'tokenizer_config.json'),
          ).readAsString(),
          '{"eos_token":"<eos>"}',
        );
        expect(
          await File(
            p.join(sandboxDir.path, 'special_tokens_map.json'),
          ).readAsString(),
          '{"additional_special_tokens":[]}',
        );
      },
    );

    test('imports sidecars after a manual tokenizer selection', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manual_tokenizer_sidecars_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final sourceDir = Directory(p.join(dir.path, 'source'));
      final tokenizerDir = Directory(p.join(dir.path, 'tokenizer'));
      final sandboxDir = Directory(p.join(dir.path, 'sandbox'));
      await sourceDir.create();
      await tokenizerDir.create();
      await sandboxDir.create();
      final sourceModel = File(p.join(sourceDir.path, 'gemma-mobile.litertlm'));
      final importedModel = File(
        p.join(sandboxDir.path, 'gemma-mobile.litertlm'),
      );
      final selectedTokenizer = File(
        p.join(tokenizerDir.path, 'tokenizer.json'),
      );
      final generationConfig = File(
        p.join(sourceDir.path, 'generation_config.json'),
      );
      final tokenizerConfig = File(
        p.join(tokenizerDir.path, 'tokenizer_config.json'),
      );
      final specialTokens = File(
        p.join(tokenizerDir.path, 'special_tokens_map.json'),
      );
      await sourceModel.writeAsString('model');
      await importedModel.writeAsString('model');
      await selectedTokenizer.writeAsString('{"kind":"tokenizer"}');
      await generationConfig.writeAsString('{"eos_token_id":106}');
      await tokenizerConfig.writeAsString('{"eos_token":"<eos>"}');
      await specialTokens.writeAsString('{"additional_special_tokens":[]}');

      final logs = <String>[];
      final result = await importSelectedTokenizerForNative(
        sourceModel: sourceModel,
        selectedTokenizer: selectedTokenizer,
        importedModel: importedModel,
        onLog: logs.add,
      );

      expect(
        result.tokenizer.file.path,
        p.join(sandboxDir.path, 'tokenizer.json'),
      );
      expect(result.tokenizer.cached, isFalse);
      expect(result.sidecars.where((sidecar) => sidecar.ready), hasLength(3));
      expect(selectedTokenizerImportStatus(result), 'Ready: tokenizer.json');
      expect(
        selectedTokenizerImportLogLines(result),
        contains(
          'Tokenizer ready for native runtime: '
          '${p.join(sandboxDir.path, 'tokenizer.json')}',
        ),
      );
      expect(
        await File(
          p.join(sandboxDir.path, 'generation_config.json'),
        ).readAsString(),
        '{"eos_token_id":106}',
      );
      expect(
        await File(
          p.join(sandboxDir.path, 'tokenizer_config.json'),
        ).readAsString(),
        '{"eos_token":"<eos>"}',
      );
      expect(
        await File(
          p.join(sandboxDir.path, 'special_tokens_map.json'),
        ).readAsString(),
        '{"additional_special_tokens":[]}',
      );
      expect(logs.any((log) => log.startsWith('Imported tokenizer:')), isTrue);
    });

    test(
      'restores a known tokenizer path beside a saved native model',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_saved_tokenizer_restore_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final sourceDir = Directory(p.join(dir.path, 'source'));
        final tokenizerDir = Directory(p.join(dir.path, 'tokenizer'));
        final sandboxDir = Directory(p.join(dir.path, 'sandbox'));
        await sourceDir.create();
        await tokenizerDir.create();
        await sandboxDir.create();
        final sourceModel = File(
          p.join(sourceDir.path, 'gemma-mobile.litertlm'),
        );
        final importedModel = File(
          p.join(sandboxDir.path, 'gemma-mobile.litertlm'),
        );
        final knownTokenizer = File(
          p.join(tokenizerDir.path, 'tokenizer.json'),
        );
        final generationConfig = File(
          p.join(sourceDir.path, 'generation_config.json'),
        );
        final tokenizerConfig = File(
          p.join(tokenizerDir.path, 'tokenizer_config.json'),
        );
        await sourceModel.writeAsString('model');
        await importedModel.writeAsString('model');
        await knownTokenizer.writeAsString('{"kind":"tokenizer"}');
        await generationConfig.writeAsString('{"eos_token_id":106}');
        await tokenizerConfig.writeAsString('{"chat_template":"gemma"}');

        final result = await restoreKnownTokenizerForNative(
          sourceModel: sourceModel,
          knownTokenizer: knownTokenizer,
          importedModel: importedModel,
        );

        expect(result, isNotNull);
        expect(
          result!.tokenizer.file.path,
          p.join(sandboxDir.path, 'tokenizer.json'),
        );
        expect(
          await result.tokenizer.file.readAsString(),
          '{"kind":"tokenizer"}',
        );
        expect(result.sidecars.where((sidecar) => sidecar.ready), hasLength(2));
        expect(
          await File(
            p.join(sandboxDir.path, 'generation_config.json'),
          ).readAsString(),
          '{"eos_token_id":106}',
        );
        expect(
          await File(
            p.join(sandboxDir.path, 'tokenizer_config.json'),
          ).readAsString(),
          '{"chat_template":"gemma"}',
        );
      },
    );

    test(
      'skips known tokenizer restore when saved metadata is stale',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_saved_tokenizer_stale_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final importedModel = File(p.join(dir.path, 'model.litertlm'));
        await importedModel.writeAsString('model');

        final result = await restoreKnownTokenizerForNative(
          sourceModel: importedModel,
          knownTokenizer: File(p.join(dir.path, 'missing-tokenizer.json')),
          importedModel: importedModel,
        );

        expect(result, isNull);
        expect(
          await File(p.join(dir.path, 'tokenizer.json')).exists(),
          isFalse,
        );
      },
    );

    test('formats manual tokenizer filename mismatch logs', () {
      expect(
        selectedTokenizerFilenameMismatchLogLine('/tmp/custom-tokenizer.json'),
        'Selected tokenizer file is not named tokenizer.json: '
        '/tmp/custom-tokenizer.json',
      );
    });

    test('imports companion model sidecars without path traversal', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_sidecar_import_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final sourceDir = Directory(p.join(dir.path, 'source'));
      final targetDir = Directory(p.join(dir.path, 'target'));
      await sourceDir.create();
      await targetDir.create();
      await File(
        p.join(sourceDir.path, 'tokenizer_config.json'),
      ).writeAsString('{}');
      await File(p.join(sourceDir.path, 'config.json')).writeAsString('{}');

      final results = await importCompanionModelSidecarsIfAvailable(
        sourceDirectory: sourceDir,
        targetDirectory: targetDir,
        filenames: [
          'tokenizer.json',
          'tokenizer_config.json',
          '../secret.json',
          'config.json',
          'missing.json',
        ],
      );

      expect(results.map((result) => result.filename), [
        'tokenizer_config.json',
        'config.json',
        'missing.json',
      ]);
      expect(results.where((result) => result.ready), hasLength(2));
      expect(
        await File(p.join(targetDir.path, 'config.json')).exists(),
        isTrue,
      );
      expect(
        companionModelSidecarImportLogLines(results),
        isNot(anyElement(contains('missing.json'))),
      );
      expect(
        companionModelSidecarImportLogLines(results),
        contains(
          'Model sidecar imported config.json from '
          '${p.join(sourceDir.path, 'config.json')} to '
          '${p.join(targetDir.path, 'config.json')}',
        ),
      );
    });

    test('reports a missing companion tokenizer without writing one', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_tokenizer_import_missing_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final modelName =
          'missing-tokenizer-${DateTime.now().microsecondsSinceEpoch}.litertlm';
      final sourceModel = File(p.join(dir.path, 'source', modelName));
      final importedModel = File(p.join(dir.path, 'sandbox', modelName));
      await sourceModel.parent.create(recursive: true);
      await importedModel.parent.create(recursive: true);
      await sourceModel.writeAsString('model');
      await importedModel.writeAsString('model');

      final result = await importCompanionTokenizerIfAvailable(
        sourceModel: sourceModel,
        importedModel: importedModel,
      );

      expect(result.outcome, CompanionTokenizerImportOutcome.missing);
      expect(result.ready, isFalse);
      expect(result.source, isNull);
      expect(
        companionTokenizerImportLogLine(result),
        'No readable companion tokenizer.json found',
      );
      expect(
        companionTokenizerMissingDetailedLogLine(sourceModel.path),
        'No readable companion tokenizer.json found for $modelName; native '
        'preview can still run token ids, and the tokenizer button can import '
        'tokenizer.json when text decoding is needed',
      );
      expect(await result.target.exists(), isFalse);
    });

    test('formats skipped companion tokenizer import logs', () {
      final result = CompanionTokenizerImportResult(
        outcome: CompanionTokenizerImportOutcome.skipped,
        target: File('/sandbox/tokenizer.json'),
        source: File('/source/tokenizer.json'),
        error: StateError('permission denied'),
      );

      expect(
        companionTokenizerImportLogLine(result),
        'Companion tokenizer import skipped from /source/tokenizer.json: '
        'Bad state: permission denied',
      );
      expect(
        companionTokenizerImportStatus(result),
        'Tokenizer import skipped: Bad state: permission denied',
      );
      expect(
        companionTokenizerImportLogLines(
          result,
          sourceModelPath: '/source/model.litertlm',
        ),
        [
          'Companion tokenizer import skipped from /source/tokenizer.json: '
              'Bad state: permission denied',
        ],
      );
    });

    test(
      'finds tokenizer recursively when its path contains the model hint',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_tokenizer_recursive_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final model = File(p.join(dir.path, 'functiongemma-mobile.litertlm'));
        final unrelated = File(
          p.join(dir.path, 'other-model', 'tokenizer.json'),
        );
        final tokenizer = File(
          p.join(dir.path, 'functiongemma-mobile', 'assets', 'tokenizer.json'),
        );
        await model.writeAsString('model');
        await unrelated.parent.create(recursive: true);
        await unrelated.writeAsString('{}');
        await tokenizer.parent.create(recursive: true);
        await tokenizer.writeAsString('{}');

        expect((await findCompanionTokenizerFile(model))?.path, tokenizer.path);
      },
    );

    test(
      'returns null when no companion tokenizer matches the model hint',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_tokenizer_missing_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final model = File(
          p.join(
            dir.path,
            'model-without-tokenizer-${DateTime.now().microsecondsSinceEpoch}.litertlm',
          ),
        );
        final unrelated = File(
          p.join(dir.path, 'unrelated-model', 'tokenizer.json'),
        );
        await model.writeAsString('model');
        await unrelated.parent.create(recursive: true);
        await unrelated.writeAsString('{}');

        expect(await findCompanionTokenizerFile(model), isNull);
      },
    );
  });

  group('status messages', () {
    test('declares common status labels', () {
      expect(unknownPlatformVersionStatus, 'Unknown');
      expect(idleStatus, 'Idle');
      expect(uncheckedStatus, 'Unchecked');
      expect(readyStatus, 'Ready');
    });

    test('formats platform exceptions and plain errors', () {
      expect(
        requestErrorMessage(
          PlatformException(code: 'AQLI_EDGE_FAILED', message: 'No delegate'),
        ),
        'AQLI_EDGE_FAILED: No delegate',
      );
      expect(
        requestErrorMessage(StateError('bad state')),
        contains('bad state'),
      );
    });

    test('classifies Hugging Face download errors', () {
      expect(
        downloadStatusForError('401 restricted model requires authentication'),
        'Needs Hugging Face access token',
      );
      expect(
        downloadStatusForError(unsupportedMobileModelDownloadMessage),
        'No mobile model file',
      );
      expect(downloadStatusForError('403 forbidden'), 'Access denied');
      expect(downloadStatusForError('socket closed'), 'Failed');
      expect(
        friendlyDownloadError(
          '401 restricted model',
          modelId: 'litert-community/model',
        ),
        contains('Paste a Hugging Face token'),
      );
      expect(
        friendlyDownloadError(
          unsupportedMobileModelDownloadMessage,
          modelId: 'litert-community/model',
        ),
        contains('.litertlm, .litert, .tflite, .task, .onnx, .bin'),
      );
      final onnxOnlyMessage =
          unsupportedMobileModelDownloadMessageForExtensions(
            onnxMobileModelExtensions,
          );
      expect(
        onnxOnlyMessage,
        'Repository has no supported mobile model file. '
        'Selected format accepts: .onnx',
      );
      expect(
        friendlyDownloadError(
          onnxOnlyMessage,
          modelId: 'litert-community/model',
        ),
        onnxOnlyMessage,
      );
    });

    test('formats download progress state', () {
      final active = downloadProgressState(
        completedFiles: 1,
        fileCount: 4,
        filename: 'model.litertlm',
      );
      final cached = downloadProgressState(
        completedFiles: 2,
        fileCount: 4,
        filename: 'model.litertlm',
        skipped: true,
      );

      expect(active?.progress, 0.25);
      expect(active?.status, 'Downloading model.litertlm');
      expect(cached?.progress, 0.5);
      expect(cached?.status, 'Using cached model.litertlm');
    });

    test('bounds download progress and ignores empty batches', () {
      expect(
        downloadProgressState(
          completedFiles: 5,
          fileCount: 4,
          filename: 'model.litertlm',
        )?.progress,
        1.0,
      );
      expect(
        downloadProgressState(
          completedFiles: -1,
          fileCount: 4,
          filename: 'model.litertlm',
        )?.progress,
        0.0,
      );
      expect(
        downloadProgressState(
          completedFiles: 1,
          fileCount: 0,
          filename: 'model.litertlm',
        ),
        isNull,
      );
    });

    test('detects memory and external Aqli model paths', () {
      expect(isMemoryModelPath(null), isTrue);
      expect(isMemoryModelPath(model_uri.defaultMemoryModelPath), isTrue);
      expect(isMemoryModelPath('/tmp/model.litertlm'), isFalse);
      expect(
        shouldImportExternalModelPath(
          p.join('/Users', 'aba', '.aqli', 'models', 'blobs', 'm.litertlm'),
        ),
        isTrue,
      );
      expect(shouldImportExternalModelPath('/tmp/m.litertlm'), isFalse);
    });

    test('requests read access only for Aqli model permission errors', () {
      final aqliPath = p.join(
        '/Users',
        'aba',
        '.aqli',
        'models',
        'blobs',
        'm.litertlm',
      );

      expect(
        shouldRequestReadAccessForModelPath(
          aqliPath,
          FileSystemException('Operation not permitted', aqliPath),
        ),
        isTrue,
      );
      expect(
        shouldRequestReadAccessForModelPath(
          '/tmp/m.litertlm',
          FileSystemException('Operation not permitted', '/tmp/m.litertlm'),
        ),
        isFalse,
      );
      expect(
        shouldRequestReadAccessForModelPath(aqliPath, StateError('missing')),
        isFalse,
      );
    });
  });

  group('kaggle model helpers', () {
    test('normalizes handles and chooses target filenames', () {
      expect(
        normalizeKaggleModelHandle(
          'https://www.kaggle.com/models/google/gemma/tfLite/gemma-2b-it',
        ),
        'google/gemma/tfLite/gemma-2b-it',
      );
      expect(
        kaggleDownloadTargetFilename(
          handle: 'google/gemma/tfLite/gemma-2b-it',
          filePath: '',
        ),
        'gemma-2b-it_v1.tar.gz',
      );
      expect(
        kaggleDownloadTargetFilename(
          handle: 'google/gemma/tfLite/gemma-2b-it',
          filePath: '1/gemma-2b-it.tflite',
        ),
        'gemma-2b-it.tflite',
      );
      expect(
        () => kaggleDownloadTargetFilename(
          handle: 'google/gemma/tfLite/gemma-2b-it',
          filePath: '../secret.tflite',
        ),
        throwsStateError,
      );
    });

    test('formats Kaggle auth and model-file failures', () {
      expect(
        kaggleDownloadStatusForError('401 unauthorized'),
        'Needs Kaggle credentials',
      );
      expect(
        kaggleDownloadStatusForError(unsupportedMobileModelDownloadMessage),
        'No mobile model file',
      );
      expect(kaggleDownloadStatusForError('socket closed'), 'Failed');
      expect(
        friendlyKaggleDownloadError(
          '403 forbidden',
          handle: 'google/gemma/tfLite/gemma-2b-it',
        ),
        contains('username:key'),
      );
      expect(
        friendlyKaggleDownloadError(
          unsupportedMobileModelDownloadMessage,
          handle: 'google/gemma/tfLite/gemma-2b-it',
        ),
        contains('.litertlm, .litert, .tflite, .task, .onnx, .bin'),
      );
    });

    test(
      'extracts Kaggle tar.gz archives and selects mobile artifacts',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_kaggle_extract_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });
        final archive = File(p.join(dir.path, 'model_v1.tar.gz'));
        await archive.writeAsBytes(
          _tarGzBytes({
            'mobile/model.tflite': [1, 2, 3],
            'mobile/tokenizer.json': utf8.encode('{}'),
            '../secret.tflite': [9],
          }),
        );
        final logs = <String>[];

        final result = await extractKaggleModelArchive(
          archive: archive,
          targetDir: dir,
          onLog: logs.add,
        );
        final primary = await findPrimaryMobileModelFile(
          dir,
          preferredExtensions: litertMobileModelExtensions,
        );

        expect(
          result.files.map((file) => p.relative(file.path, from: dir.path)),
          ['mobile/model.tflite', 'mobile/tokenizer.json'],
        );
        expect(result.unsafeEntries, 1);
        expect(result.skippedEntries, 0);
        expect(
          await File(p.join(dir.path, 'mobile/model.tflite')).readAsBytes(),
          [1, 2, 3],
        );
        expect(primary?.path, p.join(dir.path, 'mobile/model.tflite'));
        expect(logs, ['Skipped unsafe Kaggle archive entry: ../secret.tflite']);
        expect(kaggleArchiveExtractionLogLines(result), [
          'Extracted Kaggle archive: 2 files',
          'Skipped 1 unsafe archive entry',
        ]);
      },
    );
  });

  group('remote model manifests', () {
    test('writes a provider manifest with relative mobile artifacts', () async {
      final dir = await Directory.systemTemp.createTemp('aqli_edge_manifest_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final model = File(p.join(dir.path, 'mobile', 'model.tflite'));
      final tokenizer = File(p.join(dir.path, 'mobile', 'tokenizer.json'));
      final readme = File(p.join(dir.path, 'README.md'));
      final partialManifest = File(
        p.join(dir.path, '$remoteModelManifestFilename.part'),
      );
      await model.parent.create(recursive: true);
      await model.writeAsBytes([1, 2, 3]);
      await tokenizer.writeAsString('{}');
      await readme.writeAsString('docs');
      await partialManifest.writeAsString('stale partial');

      final result = await writeRemoteModelManifest(
        rootDir: dir,
        selectedModel: model,
        provider: 'kaggle',
        sourceId: 'google/gemma/tfLite/mobile',
        format: AqliEdgeModelFormat.litert,
        createdAt: DateTime.utc(2026, 5, 27, 1, 2, 3),
      );
      final json =
          jsonDecode(await result.file.readAsString()) as Map<String, Object?>;

      expect(result.file.path, p.join(dir.path, remoteModelManifestFilename));
      expect(await partialManifest.exists(), isFalse);
      expect(result.manifest.selectedArtifact, 'mobile/model.tflite');
      expect(json['schemaVersion'], 1);
      expect(json['provider'], 'kaggle');
      expect(json['sourceId'], 'google/gemma/tfLite/mobile');
      expect(json['format'], 'litert');
      expect(json['selectedArtifact'], 'mobile/model.tflite');
      expect(json['artifacts'], [
        'mobile/model.tflite',
        'mobile/tokenizer.json',
      ]);
      final fingerprints = json['artifactFingerprints'] as Map<String, Object?>;
      expect(fingerprints.keys, [
        'mobile/model.tflite',
        'mobile/tokenizer.json',
      ]);
      expect(fingerprints['mobile/model.tflite'], startsWith('3:'));
      expect(fingerprints['mobile/tokenizer.json'], startsWith('2:'));
      expect(json['createdAt'], '2026-05-27T01:02:03.000Z');
      expect(
        remoteModelManifestLogLine(result),
        startsWith('Model manifest written:'),
      );
    });

    test('restores the selected artifact from a matching manifest', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manifest_restore_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final scannedFirst = File(p.join(dir.path, 'aaa.litertlm'));
      final selected = File(p.join(dir.path, 'mobile', 'selected.tflite'));
      await selected.parent.create(recursive: true);
      await scannedFirst.writeAsBytes([0]);
      await selected.writeAsBytes([1, 2, 3]);

      await writeRemoteModelManifest(
        rootDir: dir,
        selectedModel: selected,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
        createdAt: DateTime.utc(2026, 5, 27, 4, 5, 6),
      );

      final read = await readRemoteModelManifest(dir);
      final restored = await selectedRemoteModelManifestArtifact(
        rootDir: dir,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );

      expect(read?.manifest.selectedArtifact, 'mobile/selected.tflite');
      expect(restored?.path, selected.path);
      expect(
        remoteModelManifestRestoreLogLine(selected),
        startsWith('Restored downloaded model from manifest:'),
      );
    });

    test('falls back to scan when manifest fingerprints change', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manifest_fingerprint_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final selected = File(p.join(dir.path, 'mobile', 'selected.tflite'));
      await selected.parent.create(recursive: true);
      await selected.writeAsBytes([1, 2, 3]);
      await writeRemoteModelManifest(
        rootDir: dir,
        selectedModel: selected,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );

      await selected.writeAsBytes([1, 2, 3, 4]);
      final selectedFromManifest = await selectedRemoteModelManifestArtifact(
        rootDir: dir,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );
      final inspected = await inspectRemoteModelCache(
        rootDir: dir,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );
      final restored = await restoreRemoteModelCache(
        rootDir: dir,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );

      expect(selectedFromManifest, isNull);
      expect(inspected.canRestore, isTrue);
      expect(
        inspected.summary,
        contains('Scan fallback: mobile/selected.tflite'),
      );
      expect(inspected.summary, contains('manifest artifact changed'));
      expect(restored?.modelFile.path, selected.path);
      expect(restored?.fromManifest, isFalse);
      expect(restored?.promotedManifest, isNotNull);
    });

    test(
      'restores scanned cache files and promotes them to manifest',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_manifest_scan_restore_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });
        final scanned = File(p.join(dir.path, 'mobile_actions.litertlm'));
        await scanned.writeAsBytes([1, 2, 3]);

        final restored = (await restoreRemoteModelCache(
          rootDir: dir,
          provider: 'huggingFace',
          sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
          format: AqliEdgeModelFormat.litert,
        ))!;
        final passiveStatus = await inspectRemoteModelCache(
          rootDir: dir,
          provider: 'huggingFace',
          sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
          format: AqliEdgeModelFormat.litert,
          scanFallback: false,
        );
        final presentation = remoteModelCacheRestorePresentation(restored);

        expect(restored.modelFile.path, scanned.path);
        expect(restored.fromManifest, isFalse);
        expect(restored.promotedManifest, isNotNull);
        expect(restored.promotionError, isNull);
        expect(
          remoteModelCacheRestoreStatus(restored),
          'Restored by scan: mobile_actions.litertlm',
        );
        expect(presentation.modelFile.path, scanned.path);
        expect(
          presentation.status,
          'Restored by scan: mobile_actions.litertlm',
        );
        expect(
          presentation.logLines,
          containsAll([
            'Model manifest written: ${restored.promotedManifest?.file.path}',
            'Restored downloaded model: ${scanned.path}',
          ]),
        );
        expect(
          remoteModelCacheRestoreLogLine(restored),
          'Restored downloaded model: ${scanned.path}',
        );
        expect(passiveStatus.canRestore, isTrue);
        expect(
          passiveStatus.summary,
          'Ready from manifest: mobile_actions.litertlm',
        );
      },
    );

    test('inspects cache state from manifest and scan fallback', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manifest_inspect_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final scannedFirst = File(p.join(dir.path, 'aaa.litertlm'));
      final selected = File(p.join(dir.path, 'mobile', 'selected.tflite'));
      await selected.parent.create(recursive: true);
      await scannedFirst.writeAsBytes([0]);
      await selected.writeAsBytes([1, 2, 3]);
      await writeRemoteModelManifest(
        rootDir: dir,
        selectedModel: selected,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );

      final manifestReady = await inspectRemoteModelCache(
        rootDir: dir,
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma-270m-ft-mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );
      final scanFallback = await inspectRemoteModelCache(
        rootDir: dir,
        provider: 'kaggle',
        sourceId: 'google/gemma/tfLite/mobile',
        format: AqliEdgeModelFormat.litert,
      );
      final passiveStatus = await inspectRemoteModelCache(
        rootDir: dir,
        provider: 'kaggle',
        sourceId: 'google/gemma/tfLite/mobile',
        format: AqliEdgeModelFormat.litert,
        scanFallback: false,
      );

      expect(manifestReady.canRestore, isTrue);
      expect(manifestReady.restoreFile?.path, selected.path);
      expect(
        manifestReady.summary,
        'Ready from manifest: mobile/selected.tflite',
      );
      expect(scanFallback.canRestore, isTrue);
      expect(scanFallback.restoreFile?.path, scannedFirst.path);
      expect(scanFallback.summary, contains('Scan fallback: aaa.litertlm'));
      expect(scanFallback.summary, contains('manifest provider is'));
      expect(passiveStatus.canRestore, isFalse);
      expect(passiveStatus.summary, contains('Cache manifest not reusable'));
    });

    test('skips stale or mismatched manifests', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manifest_stale_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final model = File(p.join(dir.path, 'model.tflite'));
      await model.writeAsBytes([1]);
      await writeRemoteModelManifest(
        rootDir: dir,
        selectedModel: model,
        provider: 'kaggle',
        sourceId: 'google/gemma/tfLite/mobile',
        format: AqliEdgeModelFormat.litert,
      );

      expect(
        await selectedRemoteModelManifestArtifact(
          rootDir: dir,
          provider: 'huggingFace',
          sourceId: 'google/gemma/tfLite/mobile',
          format: AqliEdgeModelFormat.litert,
        ),
        isNull,
      );
      expect(
        await selectedRemoteModelManifestArtifact(
          rootDir: dir,
          provider: 'kaggle',
          sourceId: 'google/gemma/tfLite/mobile',
          format: AqliEdgeModelFormat.onnx,
        ),
        isNull,
      );
    });

    test('ignores unsafe manifest-selected paths', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manifest_unsafe_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final file = File(p.join(dir.path, remoteModelManifestFilename));
      await file.writeAsString(
        jsonEncode({
          'schemaVersion': 1,
          'provider': 'kaggle',
          'sourceId': 'google/gemma/tfLite/mobile',
          'format': 'litert',
          'selectedArtifact': '../secret.tflite',
          'artifacts': ['../secret.tflite'],
          'createdAt': DateTime.utc(2026, 5, 27).toIso8601String(),
        }),
      );

      expect(
        await selectedRemoteModelManifestArtifact(
          rootDir: dir,
          provider: 'kaggle',
          sourceId: 'google/gemma/tfLite/mobile',
          format: AqliEdgeModelFormat.litert,
        ),
        isNull,
      );
    });

    test('reports empty remote cache directories', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_manifest_empty_',
      );
      final missing = Directory(p.join(dir.path, 'missing'));
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      expect(
        (await inspectRemoteModelCache(
          rootDir: missing,
          provider: 'huggingFace',
          sourceId: 'owner/model',
          format: AqliEdgeModelFormat.litert,
        )).summary,
        'No cache directory',
      );
      expect(
        (await inspectRemoteModelCache(
          rootDir: dir,
          provider: 'huggingFace',
          sourceId: 'owner/model',
          format: AqliEdgeModelFormat.onnx,
        )).summary,
        'No onnx cache (manifest missing)',
      );
    });

    test(
      'rejects selected manifest artifacts outside the root directory',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_manifest_root_',
        );
        final outside = await Directory.systemTemp.createTemp(
          'aqli_edge_manifest_outside_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
          if (await outside.exists()) {
            await outside.delete(recursive: true);
          }
        });
        final model = File(p.join(outside.path, 'model.tflite'));
        await model.writeAsBytes([1]);

        expect(
          () => writeRemoteModelManifest(
            rootDir: dir,
            selectedModel: model,
            provider: 'kaggle',
            sourceId: 'google/gemma/tfLite/mobile',
            format: AqliEdgeModelFormat.litert,
          ),
          throwsStateError,
        );
      },
    );
  });

  group('download directories', () {
    test('normalizes typed directory state', () {
      final selected = downloadDirectoryTextState('  /tmp/aqli-models  ');
      final cleared = downloadDirectoryTextState('   ');

      expect(selected.path, '/tmp/aqli-models');
      expect(selected.status, downloadDirectorySelectedStatus);
      expect(cleared.path, isNull);
      expect(cleared.status, isNull);
    });

    test('prefers typed download directory over stored selection', () {
      final selected = explicitDownloadDirectory(
        typedPath: ' /tmp/typed ',
        selectedPath: '/tmp/selected',
      );
      final fallback = explicitDownloadDirectory(
        typedPath: ' ',
        selectedPath: ' /tmp/selected ',
      );
      final empty = explicitDownloadDirectory(typedPath: '', selectedPath: '');

      expect(selected?.path, '/tmp/typed');
      expect(fallback?.path, '/tmp/selected');
      expect(empty, isNull);
    });

    test('describes existing download directory resolution source', () {
      final typed = existingDownloadDirectoryResolution(
        typedPath: ' /tmp/typed ',
        selectedPath: '/tmp/selected',
      );
      final selected = existingDownloadDirectoryResolution(
        typedPath: ' ',
        selectedPath: ' /tmp/selected ',
      );
      final missing = existingDownloadDirectoryResolution(
        typedPath: '',
        selectedPath: '',
      );

      expect(typed.directory?.path, '/tmp/typed');
      expect(typed.source, DownloadDirectoryResolutionSource.typed);
      expect(typed.fromTypedInput, isTrue);
      expect(selected.directory?.path, '/tmp/selected');
      expect(selected.source, DownloadDirectoryResolutionSource.selected);
      expect(selected.fromStoredSelection, isTrue);
      expect(missing.hasDirectory, isFalse);
      expect(missing.source, DownloadDirectoryResolutionSource.missing);
    });

    test('formats Hugging Face cache directory names', () {
      expect(
        huggingFaceCacheDirectoryName(
          ' litert-community/functiongemma-270m-ft-mobile-actions ',
        ),
        'litert-community__functiongemma-270m-ft-mobile-actions',
      );
      expect(
        huggingFaceCacheDirectoryName(' litert-community / model.git '),
        'litert-community__model',
      );
      expect(huggingFaceCacheDirectoryName('   '), 'model');
    });

    test('formats download directory status and log lines', () {
      final dir = Directory('/tmp/aqli-models');

      expect(downloadDirectorySelectedStatus, 'Directory selected');
      expect(defaultDownloadDirectoryStatus, 'Using default directory');
      expect(downloadDirectoryRequiredStatus, 'Directory required');
      expect(
        downloadDirectoryPickerAlreadyOpenLogLine,
        'Download directory picker is already open',
      );
      expect(
        downloadDirectoryPickerOpeningLogLine,
        'Opening download directory picker',
      );
      expect(
        downloadDirectoryPickerCancelledLogLine,
        'Download directory picker cancelled',
      );
      expect(
        downloadDirectoryPickerWaitLogLine,
        'Wait for the open download directory picker first',
      );
      expect(
        downloadCancelledNoDirectoryLogLine,
        'Download cancelled because no directory was selected',
      );
      expect(
        downloadDirectorySelectedLogLine(dir),
        'Download directory selected: /tmp/aqli-models',
      );
      expect(
        defaultDownloadDirectoryLogLine(dir),
        'Using default download directory: /tmp/aqli-models',
      );
      expect(
        downloadDirectoryPickerFailedLogLine('permission denied'),
        'Download directory picker failed: permission denied',
      );
    });
  });

  group('remote model sources', () {
    test('builds provider identities from selected remote source', () {
      final hf = remoteModelSourceIdentity(
        source: ModelSource.huggingFace,
        huggingFaceModelId: 'litert-community/mobile-actions',
        kaggleHandle: defaultKaggleModelHandle,
      );
      final kaggle = remoteModelSourceIdentity(
        source: ModelSource.kaggle,
        huggingFaceModelId: 'litert-community/mobile-actions',
        kaggleHandle: 'google/gemma/tfLite/gemma-2b-it',
      );

      expect(hf?.provider, 'huggingFace');
      expect(hf?.sourceId, 'litert-community/mobile-actions');
      expect(kaggle?.provider, 'kaggle');
      expect(kaggle?.sourceId, 'google/gemma/tfLite/gemma-2b-it');
      expect(
        remoteModelSourceIdentity(
          source: ModelSource.local,
          huggingFaceModelId: 'litert-community/mobile-actions',
          kaggleHandle: defaultKaggleModelHandle,
        ),
        isNull,
      );
      expect(remoteModelProviderId(ModelSource.local), 'local');
    });

    test('formats cache status and miss presentation', () {
      final miss = remoteModelCacheMissPresentation(
        source: ModelSource.huggingFace,
        sourceId: 'litert-community/mobile-actions',
        format: AqliEdgeModelFormat.litert,
      );

      expect(
        remoteModelScheduledCacheStatus(ModelSource.huggingFace),
        remoteModelCachePendingStatus,
      );
      expect(
        remoteModelScheduledCacheStatus(ModelSource.local),
        remoteModelLocalSourceStatus,
      );
      expect(remoteModelCacheCheckingStatus, 'Checking cache');
      expect(
        remoteModelCacheSearchLogLine(ModelSource.kaggle),
        'Looking for cached Kaggle model',
      );
      expect(
        remoteModelCacheRefreshLogLine(ModelSource.huggingFace),
        'Refreshing Hugging Face cache status with folder scan',
      );
      expect(
        remoteModelCacheStatusLogLine('Ready from manifest: model.tflite'),
        'Remote cache status: Ready from manifest: model.tflite',
      );
      expect(miss.status, remoteModelNoCachedStatus);
      expect(
        miss.logLine,
        'No cached Hugging Face model found for '
        'litert-community/mobile-actions (litert)',
      );
    });

    test('formats default target directories per provider', () {
      final base = Directory('/tmp/aqli-edge-support');

      expect(
        defaultRemoteModelTargetDirectory(
          applicationSupportDirectory: base,
          source: ModelSource.huggingFace,
          huggingFaceModelId: ' litert-community / mobile-actions.git ',
          kaggleHandle: defaultKaggleModelHandle,
        ).path,
        p.join(
          base.path,
          'aqli_edge',
          'models',
          'litert-community__mobile-actions',
        ),
      );
      expect(
        defaultRemoteModelTargetDirectory(
          applicationSupportDirectory: base,
          source: ModelSource.kaggle,
          huggingFaceModelId: 'litert-community/mobile-actions',
          kaggleHandle: 'google/gemma/tfLite/gemma-2b-it/2',
        ).path,
        p.join(
          base.path,
          'aqli_edge',
          'models',
          'kaggle',
          'google__gemma__tfLite__gemma-2b-it__2',
        ),
      );
    });

    test('prefers explicit target directories before provider defaults', () {
      final base = Directory('/tmp/aqli-edge-support');

      expect(
        remoteModelTargetDirectory(
          applicationSupportDirectory: base,
          source: ModelSource.huggingFace,
          huggingFaceModelId: 'litert-community/mobile-actions',
          kaggleHandle: defaultKaggleModelHandle,
          typedDownloadDirectory: ' /tmp/typed ',
          selectedDownloadDirectory: '/tmp/selected',
        ).path,
        '/tmp/typed',
      );
      expect(
        remoteModelTargetDirectory(
          applicationSupportDirectory: base,
          source: ModelSource.kaggle,
          huggingFaceModelId: 'litert-community/mobile-actions',
          kaggleHandle: defaultKaggleModelHandle,
          typedDownloadDirectory: ' ',
          selectedDownloadDirectory: ' /tmp/selected ',
        ).path,
        '/tmp/selected',
      );
    });
  });

  group('hugging face repositories', () {
    test('resolves effective repository from input or fallback', () {
      expect(
        defaultHuggingFaceModelId,
        'litert-community/functiongemma-270m-ft-mobile-actions',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: ' litert-community/model ',
          fallback: 'default/model',
        ),
        'litert-community/model',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: '   ',
          fallback: ' default/model ',
        ),
        'default/model',
      );
      expect(
        effectiveHuggingFaceRepository(
          input:
              'https://huggingface.co/litert-community/functiongemma-270m-ft-mobile-actions/tree/main',
          fallback: 'default/model',
        ),
        'litert-community/functiongemma-270m-ft-mobile-actions',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: '   ',
          fallback: 'hf.co/google/gemma-4-E2B-it',
        ),
        'google/gemma-4-E2B-it',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: 'https://huggingface.co/org/mobile-model.git',
          fallback: 'default/model',
        ),
        'org/mobile-model',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: ' models / litert-community / mobile-actions.git / tree/main ',
          fallback: 'default/model',
        ),
        'litert-community/mobile-actions',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: 'litert-community/functiongemma/resolve/main/model.litertlm',
          fallback: 'default/model',
        ),
        'litert-community/functiongemma',
      );
      expect(
        effectiveHuggingFaceRepository(
          input: 'git@hf.co:org/mobile-model.git',
          fallback: 'default/model',
        ),
        'org/mobile-model',
      );
    });

    test('formats repository change log lines', () {
      expect(
        huggingFaceRepositoryChangeLogLine(
          input: ' litert-community/model ',
          fallback: 'default/model',
        ),
        'Repository set to: litert-community/model',
      );
      expect(
        huggingFaceRepositoryChangeLogLine(
          input:
              'https://huggingface.co/litert-community/model/resolve/main/model.litertlm',
          fallback: 'default/model',
        ),
        'Repository set to: litert-community/model',
      );
      expect(
        huggingFaceRepositoryChangeLogLine(
          input: '   ',
          fallback: 'default/model',
        ),
        'Repository cleared; using default: default/model',
      );
    });
  });

  group('kaggle models', () {
    test('normalizes handles and copied Kaggle model URLs', () {
      expect(
        effectiveKaggleModelHandle(
          input: ' google/gemma/tfLite/gemma-2b-it ',
          fallback: 'default/model/tfLite/mobile',
        ),
        'google/gemma/tfLite/gemma-2b-it',
      );
      expect(
        effectiveKaggleModelHandle(
          input:
              'https://www.kaggle.com/models/google/gemma/tfLite/gemma-2b-it',
          fallback: 'default/model/tfLite/mobile',
        ),
        'google/gemma/tfLite/gemma-2b-it',
      );
      expect(
        effectiveKaggleModelHandle(
          input:
              'https://www.kaggle.com/api/v1/models/google/gemma/tfLite/gemma-2b-it/2/download/model.tflite',
          fallback: 'default/model/tfLite/mobile',
        ),
        'google/gemma/tfLite/gemma-2b-it/2',
      );
      expect(
        effectiveKaggleModelHandle(
          input: '   ',
          fallback: 'kaggle://google/gemma/tfLite/gemma-2b-it',
        ),
        'google/gemma/tfLite/gemma-2b-it',
      );
    });

    test('formats Kaggle download paths and cache names', () {
      expect(
        kaggleApiModelDownloadPath(handle: 'google/gemma/tfLite/gemma-2b-it'),
        '/api/v1/models/google/gemma/tfLite/gemma-2b-it/1/download',
      );
      expect(
        kaggleApiModelDownloadPath(
          handle: 'google/gemma/tfLite/gemma-2b-it/2',
          filePath: 'mobile/model.tflite',
        ),
        '/api/v1/models/google/gemma/tfLite/gemma-2b-it/2/download/mobile/model.tflite',
      );
      expect(
        () => kaggleApiModelDownloadPath(
          handle: 'google/gemma/tfLite/gemma-2b-it',
          filePath: '../model.tflite',
        ),
        throwsStateError,
      );
      expect(
        kaggleModelCacheDirectoryName('google/gemma/tfLite/gemma-2b-it/2'),
        'google__gemma__tfLite__gemma-2b-it__2',
      );
      expect(
        kaggleModelArchiveFilename('google/gemma/tfLite/gemma-2b-it/2'),
        'gemma-2b-it_v2.tar.gz',
      );
    });

    test('formats Kaggle status and log lines', () {
      final file = File('/tmp/model.tflite');
      expect(
        kaggleModelChangeLogLine(
          input: 'https://www.kaggle.com/models/google/gemma/tfLite/mobile',
          fallback: defaultKaggleModelHandle,
        ),
        'Kaggle model set to: google/gemma/tfLite/mobile',
      );
      expect(
        kaggleDownloadResultLogLine(
          filename: 'model.tflite',
          result: KaggleDownloadResult(file: file, bytes: 2048, skipped: false),
        ),
        'Downloaded Kaggle model.tflite (2.0 KB)',
      );
      expect(
        downloadStatusForError(
          '401 authentication required',
          authenticationLabel: 'Kaggle credentials',
        ),
        'Needs Kaggle credentials',
      );
      expect(
        friendlyDownloadError(
          '401 authentication required',
          modelId: 'google/gemma/tfLite/mobile',
          authenticationLabel: 'Kaggle credentials',
        ),
        contains('Paste Kaggle credentials'),
      );
    });
  });

  group('model library', () {
    test('creates selection entries with stable keys and defaults', () {
      final entry = ModelLibraryEntry.selection(
        source: ModelSource.huggingFace,
        format: AqliEdgeModelFormat.litert,
        modelPath: ' /tmp/models/mobile_actions.litertlm ',
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma',
        originalPath: '/Users/aba/Downloads/mobile_actions.litertlm',
        modelBytes: 1536,
        updatedAt: DateTime.utc(2026, 5, 30, 8),
      );

      expect(entry.label, 'mobile_actions.litertlm');
      expect(entry.modelPath, '/tmp/models/mobile_actions.litertlm');
      expect(entry.key, contains('huggingFace|litert|'));
      expect(entry.provider, 'huggingFace');
      expect(entry.sourceId, 'litert-community/functiongemma');
      expect(
        entry.originalPath,
        '/Users/aba/Downloads/mobile_actions.litertlm',
      );
      expect(entry.modelBytes, 1536);
      expect(modelLibraryEntryImportDetails(entry), isNull);
      expect(
        modelLibraryUpdatedLogLine(entry, 2),
        'Model library updated: mobile_actions.litertlm (2 saved models)',
      );
      expect(
        modelLibraryForgotLogLine(entry, 0),
        'Forgot saved model: mobile_actions.litertlm (no saved models remain)',
      );
      expect(
        modelLibraryProbeUpdatedLogLine(entry),
        'Saved model probe updated: mobile_actions.litertlm',
      );
      expect(
        modelLibraryForgetMissLogLine('/tmp/models/missing.litertlm'),
        'Saved model not found: missing.litertlm',
      );
      expect(
        modelLibraryUseLatestLogLine(entry),
        'Using saved model: mobile_actions.litertlm',
      );
      expect(
        modelLibraryEntryMenuLabel(entry),
        'mobile_actions.litertlm (Hugging Face, litert)',
      );
      expect(modelLibraryFormatGroupLabel(entry.format), 'LiteRT models');
      expect(
        modelLibraryEntryCompatibilityLabel(entry),
        'litert | remote cache | not probed',
      );
      expect(
        modelLibraryCurrentStatus(hasModelPath: true, selectedEntry: entry),
        'Saved: mobile_actions.litertlm (Hugging Face, litert)',
      );
      expect(
        modelLibraryCurrentStatus(hasModelPath: true, selectedEntry: null),
        'Current model not saved',
      );
      expect(
        modelLibraryCurrentStatus(hasModelPath: false, selectedEntry: entry),
        'No model selected',
      );
      final edgeEntry = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/tmp/edge/model.onnx',
        provider: modelLibraryEdgeDirectoryProvider,
        modelBytes: 4096,
      );
      expect(modelLibraryEntrySourceLabel(edgeEntry), 'AQLI_EDGE_DIR');
      expect(
        modelLibraryEntryMenuLabel(edgeEntry),
        'model.onnx (AQLI_EDGE_DIR, onnx)',
      );
      expect(
        modelLibraryEntryImportDetails(edgeEntry),
        'Discovered by AQLI_EDGE_DIR, 4 KB',
      );
      expect(
        modelLibraryEntryCompatibilityLabel(edgeEntry),
        'onnx | edge scan | not probed',
      );
      expect(modelLibraryFormatGroupLabel(edgeEntry.format), 'ONNX models');
      final readyLocalEntry = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/imported/model.litertlm',
        originalPath: '/tmp/source/model.litertlm',
        tokenizerPath: '/tmp/imported/tokenizer.json',
        probeSummary: 'Ready: AQLI_EDGE_OK',
      );
      expect(
        modelLibraryEntryCompatibilityLabel(readyLocalEntry),
        'litert | sandbox import | tokenizer | probe ready',
      );
      final pendingEntry = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/imported/pending.litertlm',
        probeSummary: 'AQLI_EDGE_DELEGATE_NOT_READY: tokenizer unresolved',
      );
      expect(
        modelLibraryEntryCompatibilityLabel(pendingEntry),
        'litert | direct path | delegate pending',
      );
      final formatGroups = modelLibraryEntryFormatGroups([
        entry,
        edgeEntry,
        readyLocalEntry,
      ]);
      expect(formatGroups.map((group) => group.label), [
        'LiteRT models',
        'ONNX models',
      ]);
      expect(formatGroups.first.entries, [entry, readyLocalEntry]);
      expect(formatGroups.last.entries, [edgeEntry]);
      expect(modelLibraryNoSavedModelLogLine(), 'No saved model available');
      expect(modelLibraryStatus(ModelLibrary.empty()), modelLibraryEmptyStatus);
      expect(latestModelLibraryEntry(ModelLibrary.empty()), isNull);
      expect(
        findModelLibraryEntry(
          [entry],
          source: ModelSource.huggingFace,
          format: AqliEdgeModelFormat.litert,
          modelPath: '/tmp/models/mobile_actions.litertlm',
        ),
        same(entry),
      );
      expect(
        findModelLibraryEntry(
          [entry],
          source: ModelSource.huggingFace,
          format: AqliEdgeModelFormat.onnx,
          modelPath: '/tmp/models/mobile_actions.litertlm',
        ),
        isNull,
      );
      expect(
        findModelLibraryTokenizerRecoveryEntry(
          [readyLocalEntry],
          source: ModelSource.local,
          format: AqliEdgeModelFormat.litert,
          modelPath: '/tmp/imported/model.litertlm',
        ),
        same(readyLocalEntry),
      );
      expect(
        findModelLibraryTokenizerRecoveryEntry(
          [pendingEntry],
          source: ModelSource.local,
          format: AqliEdgeModelFormat.litert,
          modelPath: '/tmp/imported/pending.litertlm',
        ),
        isNull,
      );
      expect(
        modelLibraryTokenizerRecoveryLogLine(readyLocalEntry),
        'Trying saved tokenizer metadata for model.litertlm',
      );
    });

    test(
      'upserts entries by source, format, and path while preserving createdAt',
      () {
        final createdAt = DateTime.utc(2026, 5, 30, 7);
        final first = ModelLibraryEntry.selection(
          source: ModelSource.local,
          format: AqliEdgeModelFormat.onnx,
          modelPath: '/tmp/tts.onnx',
          originalPath: '/Downloads/tts.onnx',
          modelBytes: 2048,
          createdAt: createdAt,
          updatedAt: createdAt,
        );
        final replacement = ModelLibraryEntry.selection(
          source: ModelSource.local,
          format: AqliEdgeModelFormat.onnx,
          modelPath: '/tmp/tts.onnx',
          label: 'fresh.onnx',
          tokenizerPath: '/tmp/tokenizer.json',
          probeSummary: 'Ready: AQLI_EDGE_OK',
          updatedAt: createdAt.add(const Duration(hours: 1)),
        );
        final older = ModelLibraryEntry.selection(
          source: ModelSource.kaggle,
          format: AqliEdgeModelFormat.litert,
          modelPath: '/tmp/mobile.litertlm',
          updatedAt: createdAt.subtract(const Duration(hours: 1)),
        );

        final entries = upsertModelLibraryEntry(
          upsertModelLibraryEntry([older], first),
          replacement,
          maxEntries: 2,
        );

        expect(entries, hasLength(2));
        expect(entries.first.label, 'fresh.onnx');
        expect(entries.first.createdAt, createdAt);
        expect(
          entries.first.updatedAt,
          createdAt.add(const Duration(hours: 1)),
        );
        expect(entries.first.originalPath, '/Downloads/tts.onnx');
        expect(entries.first.modelBytes, 2048);
        expect(entries.first.tokenizerPath, '/tmp/tokenizer.json');
        expect(entries.first.probeSummary, 'Ready: AQLI_EDGE_OK');
        expect(
          modelLibraryEntryCompatibilityLabel(entries.first),
          'onnx | sandbox import | tokenizer | probe ready',
        );
        expect(
          modelLibraryEntryImportDetails(entries.first),
          'Imported from tts.onnx, 2 KB',
        );
        expect(
          modelLibraryStatus(
            ModelLibrary(
              schemaVersion: modelLibrarySchemaVersion,
              entries: entries,
              updatedAt: createdAt,
            ),
          ),
          '2 saved models; latest: fresh.onnx',
        );
        expect(
          latestModelLibraryEntry(
            ModelLibrary(
              schemaVersion: modelLibrarySchemaVersion,
              entries: entries,
              updatedAt: createdAt,
            ),
          ),
          same(entries.first),
        );
        expect(
          latestModelLibraryEntry(
            ModelLibrary(
              schemaVersion: modelLibrarySchemaVersion,
              entries: entries,
              updatedAt: createdAt,
            ),
            preferredFormat: AqliEdgeModelFormat.litert,
          ),
          same(entries.last),
        );
        expect(
          latestModelLibraryEntry(
            ModelLibrary(
              schemaVersion: modelLibrarySchemaVersion,
              entries: entries.take(1).toList(),
              updatedAt: createdAt,
            ),
            preferredFormat: AqliEdgeModelFormat.litert,
          ),
          same(entries.first),
        );
        expect(
          latestModelLibraryEntry(
            ModelLibrary(
              schemaVersion: modelLibrarySchemaVersion,
              entries: entries.take(1).toList(),
              updatedAt: createdAt,
            ),
            preferredFormat: AqliEdgeModelFormat.litert,
            fallbackToAnyFormat: false,
          ),
          isNull,
        );
        final cleared = upsertModelLibraryEntry(
          entries,
          entries.first.copyWith(
            clearProbeSummary: true,
            clearTokenizerPath: true,
            updatedAt: createdAt.add(const Duration(hours: 2)),
          ),
        );
        expect(cleared.first.tokenizerPath, isNull);
        expect(cleared.first.probeSummary, isNull);
        expect(cleared.first.originalPath, '/Downloads/tts.onnx');
        expect(
          modelLibraryEntryCompatibilityLabel(cleared.first),
          'onnx | sandbox import | not probed',
        );
        expect(
          modelLibraryStaleTokenizerClearedLogLine(
            entries.first,
            '/tmp/tokenizer.json',
          ),
          'Cleared stale saved tokenizer metadata for fresh.onnx: '
          'tokenizer.json',
        );
        expect(
          upsertModelLibraryEntry(entries, replacement, maxEntries: 0),
          isEmpty,
        );
      },
    );

    test('writes and reads a model library manifest', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_model_library_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = modelLibraryRootDirectory(dir);
      final entry = ModelLibraryEntry.selection(
        source: ModelSource.huggingFace,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/mobile_actions.litertlm',
        label: 'FunctionGemma Mobile',
        provider: 'huggingFace',
        sourceId: 'litert-community/functiongemma',
        originalPath: '/Users/aba/Downloads/mobile_actions.litertlm',
        modelBytes: 1048576,
        updatedAt: DateTime.utc(2026, 5, 30, 9),
      );

      final result = await rememberModelLibraryEntry(
        rootDir: root,
        entry: entry,
        updatedAt: DateTime.utc(2026, 5, 30, 9, 1),
      );
      final restored = await readModelLibrary(root);

      expect(result.file.path, endsWith(modelLibraryFilename));
      expect(restored.entries, hasLength(1));
      expect(restored.entries.single.label, 'FunctionGemma Mobile');
      expect(restored.entries.single.source, ModelSource.huggingFace);
      expect(restored.entries.single.format, AqliEdgeModelFormat.litert);
      expect(
        restored.entries.single.sourceId,
        'litert-community/functiongemma',
      );
      expect(
        restored.entries.single.originalPath,
        '/Users/aba/Downloads/mobile_actions.litertlm',
      );
      expect(restored.entries.single.modelBytes, 1048576);
      expect(
        modelLibraryLoadedLogLine(restored),
        'Model library loaded: 1 saved model: FunctionGemma Mobile',
      );
    });

    test(
      'merges scanned edge directory models into one manifest write',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_model_library_merge_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final root = modelLibraryRootDirectory(dir);
        final existing = ModelLibraryEntry.selection(
          source: ModelSource.local,
          format: AqliEdgeModelFormat.onnx,
          modelPath: '/tmp/tts.onnx',
          label: 'old tts',
          modelBytes: 128,
          updatedAt: DateTime.utc(2026, 5, 30, 9),
        );
        final library = ModelLibrary(
          schemaVersion: modelLibrarySchemaVersion,
          entries: [existing],
          updatedAt: DateTime.utc(2026, 5, 30, 9),
        );
        final scannedUpdate = ModelLibraryEntry.selection(
          source: ModelSource.local,
          format: AqliEdgeModelFormat.onnx,
          modelPath: '/tmp/tts.onnx',
          label: 'tts.onnx',
          modelBytes: 256,
        );
        final scannedNew = ModelLibraryEntry.selection(
          source: ModelSource.local,
          format: AqliEdgeModelFormat.litert,
          modelPath: '/tmp/mobile.litertlm',
        );

        final result = await mergeModelLibraryEntries(
          rootDir: root,
          library: library,
          entries: [scannedUpdate, scannedNew],
          updatedAt: DateTime.utc(2026, 5, 30, 10),
        );
        final restored = await readModelLibrary(root);

        expect(result.inputCount, 2);
        expect(result.addedEntries.single.label, 'mobile.litertlm');
        expect(result.updatedEntries.single.label, 'tts.onnx');
        expect(result.changed, isTrue);
        expect(restored.entries, hasLength(2));
        expect(restored.entries.first.label, 'mobile.litertlm');
        expect(restored.entries.last.createdAt, existing.createdAt);
        expect(restored.entries.last.modelBytes, 256);
        expect(
          aqliEdgeDirectoryScanMergedLogLine(result),
          'AQLI_EDGE_DIR library sync: 1 added, 1 updated',
        );
      },
    );

    test('forgets matching model library entries', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_model_library_forget_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = modelLibraryRootDirectory(dir);
      final litert = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/mobile.litertlm',
        updatedAt: DateTime.utc(2026, 5, 30, 9),
      );
      final onnx = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/tmp/tts.onnx',
        updatedAt: DateTime.utc(2026, 5, 30, 9, 1),
      );

      await rememberModelLibraryEntry(rootDir: root, entry: litert);
      await rememberModelLibraryEntry(rootDir: root, entry: onnx);

      final removed = await forgetModelLibraryEntry(
        rootDir: root,
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/mobile.litertlm',
        updatedAt: DateTime.utc(2026, 5, 30, 10),
      );
      final missing = await forgetModelLibraryEntry(
        rootDir: root,
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/missing.litertlm',
      );
      final restored = await readModelLibrary(root);

      expect(removed.removed, isTrue);
      expect(removed.removedEntry?.label, 'mobile.litertlm');
      expect(removed.library.entries.single.label, 'tts.onnx');
      expect(
        modelLibraryForgotLogLine(
          removed.removedEntry!,
          removed.library.entries.length,
        ),
        'Forgot saved model: mobile.litertlm (1 saved model remains)',
      );
      expect(missing.removed, isFalse);
      expect(missing.library.entries.single.label, 'tts.onnx');
      expect(restored.entries.single.label, 'tts.onnx');
    });

    test('prunes missing model library entries', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_model_library_prune_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = modelLibraryRootDirectory(dir);
      final existing = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/existing.litertlm',
        updatedAt: DateTime.utc(2026, 5, 30, 9),
      );
      final missing = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/tmp/missing.onnx',
        updatedAt: DateTime.utc(2026, 5, 30, 9, 1),
      );

      await rememberModelLibraryEntry(rootDir: root, entry: existing);
      await rememberModelLibraryEntry(rootDir: root, entry: missing);

      final removed = await pruneMissingModelLibraryEntries(
        rootDir: root,
        updatedAt: DateTime.utc(2026, 5, 30, 10),
        entryExists: (entry) async => entry.label == 'existing.litertlm',
      );
      final unchanged = await pruneMissingModelLibraryEntries(
        rootDir: root,
        entryExists: (_) async => true,
      );
      final restored = await readModelLibrary(root);

      expect(removed.checkedCount, 2);
      expect(removed.removedAny, isTrue);
      expect(removed.removedEntries.single.label, 'missing.onnx');
      expect(removed.library.entries.single.label, 'existing.litertlm');
      expect(
        modelLibraryPrunedLogLine(removed),
        'Saved model cleanup removed 1 missing model: missing.onnx',
      );
      expect(unchanged.removedAny, isFalse);
      expect(
        modelLibraryPrunedLogLine(unchanged),
        'Saved model cleanup: no missing models found',
      );
      expect(restored.entries.single.label, 'existing.litertlm');
    });

    test('hydrates saved local import metadata from manifests', () async {
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_model_library_hydrate_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final root = modelLibraryRootDirectory(dir);
      final createdAt = DateTime.utc(2026, 6, 3, 1);
      final local = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/sandbox/mobile.litertlm',
        updatedAt: createdAt,
      );
      final remote = ModelLibraryEntry.selection(
        source: ModelSource.huggingFace,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/tmp/remote/model.onnx',
        updatedAt: createdAt.add(const Duration(minutes: 1)),
      );
      final library = ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: [remote, local],
        updatedAt: createdAt,
      );

      final result = await hydrateLocalModelLibraryImportMetadata(
        rootDir: root,
        library: library,
        updatedAt: DateTime.utc(2026, 6, 3, 2),
        loadImportMetadata: (entry) async {
          expect(entry, same(local));
          return const ModelLibraryEntryImportMetadata(
            originalPath: '/Users/aba/Downloads/mobile.litertlm',
            modelBytes: 4096,
          );
        },
      );
      final restored = await readModelLibrary(root);
      final hydratedLocal = findModelLibraryEntry(
        result.library.entries,
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/sandbox/mobile.litertlm',
      );

      expect(result.checkedCount, 1);
      expect(result.hydratedAny, isTrue);
      expect(result.hydratedEntries.single.label, 'mobile.litertlm');
      expect(
        hydratedLocal?.originalPath,
        '/Users/aba/Downloads/mobile.litertlm',
      );
      expect(hydratedLocal?.modelBytes, 4096);
      expect(result.library.entries.first, same(remote));
      expect(restored.entries.last.originalPath, hydratedLocal?.originalPath);
      expect(
        modelLibraryHydratedLogLine(result),
        'Saved model metadata hydrated from local import manifest: '
        'mobile.litertlm',
      );
    });

    test('skips hydration for remote and already hydrated entries', () async {
      final root = await Directory.systemTemp.createTemp(
        'aqli_edge_model_library_hydrate_skip_',
      );
      addTearDown(() async {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      });

      final hydrated = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/tmp/sandbox/tts.onnx',
        originalPath: '/Downloads/tts.onnx',
        modelBytes: 2048,
      );
      final remote = ModelLibraryEntry.selection(
        source: ModelSource.kaggle,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/remote/mobile.litertlm',
      );
      final library = ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: [hydrated, remote],
        updatedAt: DateTime.utc(2026, 6, 3),
      );

      final result = await hydrateLocalModelLibraryImportMetadata(
        rootDir: root,
        library: library,
        loadImportMetadata: (_) async {
          fail('loader should not be called');
        },
      );

      expect(result.checkedCount, 0);
      expect(result.hydratedAny, isFalse);
      expect(result.library, same(library));
      expect(
        modelLibraryHydratedLogLine(result),
        'Saved model metadata hydration: no local import manifests found',
      );
    });

    test('formats plural model library prune summaries', () {
      final first = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.litert,
        modelPath: '/tmp/one.litertlm',
      );
      final second = ModelLibraryEntry.selection(
        source: ModelSource.local,
        format: AqliEdgeModelFormat.onnx,
        modelPath: '/tmp/two.onnx',
      );

      expect(
        modelLibraryPrunedLogLine(
          ModelLibraryPruneResult(
            file: File('/tmp/$modelLibraryFilename'),
            library: ModelLibrary.empty(),
            checkedCount: 2,
            removedEntries: [first, second],
          ),
        ),
        'Saved model cleanup removed 2 missing models',
      );
    });
  });

  group('model paths', () {
    test('normalizes empty and file-backed model paths', () {
      final empty = modelPathStateForValue(
        '   ',
        fallbackFormat: AqliEdgeModelFormat.onnx,
      );
      final litert = modelPathStateForValue(
        '  /tmp/gemma-mobile.litertlm  ',
        fallbackFormat: AqliEdgeModelFormat.onnx,
      );

      expect(empty.path, isNull);
      expect(empty.label, isNull);
      expect(empty.format, AqliEdgeModelFormat.onnx);
      expect(litert.path, '/tmp/gemma-mobile.litertlm');
      expect(litert.label, 'gemma-mobile.litertlm');
      expect(litert.format, AqliEdgeModelFormat.litert);
    });

    test('keeps fallback format when extension is unknown', () {
      final state = modelPathStateForValue(
        '/tmp/model.weights',
        fallbackFormat: AqliEdgeModelFormat.onnx,
      );

      expect(state.path, '/tmp/model.weights');
      expect(state.label, 'model.weights');
      expect(state.format, AqliEdgeModelFormat.onnx);
    });

    test('uses typed model path before selected model path for actions', () {
      expect(
        selectedModelPathForAction(
          typedPath: ' /tmp/typed.litertlm ',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        '/tmp/typed.litertlm',
      );
      expect(
        selectedModelPathForAction(
          typedPath: '   ',
          selectedModelPath: ' /tmp/selected.onnx ',
        ),
        '/tmp/selected.onnx',
      );
      expect(
        selectedModelPathForAction(typedPath: '   ', selectedModelPath: null),
        isNull,
      );
      expect(
        modelPathCopiedMessage('/tmp/gemma-mobile.litertlm'),
        'Model path copied: gemma-mobile.litertlm',
      );
      expect(
        modelPathPastedMessage('/tmp/gemma-mobile.litertlm'),
        'Model path pasted: gemma-mobile.litertlm',
      );
      expect(modelPathCopyUnavailableMessage, 'No model path selected');
      expect(modelPathCopyFailedMessage, 'Could not copy model path');
      expect(modelPathPasteUnavailableMessage, 'Clipboard has no model path');
      expect(modelPathPasteFailedMessage, 'Could not paste model path');
      expect(modelPathAlreadyAppliedMessage, 'No model path changes to apply');
      expect(
        modelPathClearPendingMessage,
        'Model path clear is already pending',
      );
      expect(sandboxImportUnavailableMessage, 'No model path selected');
      expect(
        sandboxImportFailedMessage,
        'Could not import model into app sandbox',
      );
    });

    test('normalizes pasted model paths from clipboard text', () {
      expect(
        normalizedClipboardModelPath(' "/tmp/gemma-mobile.litertlm" '),
        '/tmp/gemma-mobile.litertlm',
      );
      expect(
        normalizedClipboardModelPath("'file:///tmp/gemma-mobile.litertlm'"),
        '/tmp/gemma-mobile.litertlm',
      );
      expect(normalizedClipboardModelPath('   '), isNull);
      expect(normalizedClipboardModelPath('file:// bad'), isNull);
    });

    test('extracts pasted model paths from CLI and log text', () {
      expect(
        normalizedClipboardModelPath(
          'Model: /Users/aba/.aqli/models/blobs/gemma.litertlm',
        ),
        '/Users/aba/.aqli/models/blobs/gemma.litertlm',
      );
      expect(
        normalizedClipboardModelPath(
          'aqli run --model "/Users/aba/My Models/gemma.litertlm" --prompt hi',
        ),
        '/Users/aba/My Models/gemma.litertlm',
      );
      expect(
        normalizedClipboardModelPath(
          r'aqli run --model /Users/aba/My\ Models/gemma\ mobile.litertlm --prompt hi',
        ),
        '/Users/aba/My Models/gemma mobile.litertlm',
      );
      expect(
        normalizedClipboardModelPath(
          r'aqli run --model ~/My\ Models/gemma.litertlm --prompt hi',
        ),
        '~/My Models/gemma.litertlm',
      );
      expect(
        normalizedClipboardModelPath(
          '[aqli_edge_example] Running text request format=litert '
          'model=/tmp/mobile_actions.litertlm',
        ),
        '/tmp/mobile_actions.litertlm',
      );
      expect(
        normalizedClipboardModelPath(
          'Resolved local model index entry: '
          '/Users/aba/.aqli/models/safetensors/org/model',
        ),
        '/Users/aba/.aqli/models/safetensors/org/model',
      );
    });

    test('treats pasted filesystem paths as local model source', () {
      expect(isLocalClipboardModelPath('/tmp/gemma-mobile.litertlm'), isTrue);
      expect(isLocalClipboardModelPath('~/models/gemma.litertlm'), isTrue);
      expect(isLocalClipboardModelPath('./models/gemma.litertlm'), isTrue);
      expect(isLocalClipboardModelPath(r'C:\models\gemma.litertlm'), isTrue);
      expect(
        normalizedClipboardModelPath(r'C:\models\gemma.litertlm'),
        r'C:\models\gemma.litertlm',
      );
      expect(isLocalClipboardModelPath('memory://example-model'), isFalse);
      expect(isLocalClipboardModelPath('litert-community/model'), isFalse);

      expect(
        sourceForPastedModelPath(
          currentSource: ModelSource.huggingFace,
          modelPath: '/tmp/gemma-mobile.litertlm',
        ),
        ModelSource.local,
      );
      expect(
        sourceForModelPathInput(
          currentSource: ModelSource.huggingFace,
          modelPath: '/tmp/gemma-mobile.litertlm',
        ),
        ModelSource.local,
      );
      expect(
        sourceForPastedModelPath(
          currentSource: ModelSource.kaggle,
          modelPath: 'litert-community/model',
        ),
        ModelSource.kaggle,
      );
    });

    test('expands home-relative pasted model paths', () {
      expect(
        expandUserHomeModelPath(
          '~/models/gemma-mobile.litertlm',
          homeDirectory: '/Users/aba',
        ),
        '/Users/aba/models/gemma-mobile.litertlm',
      );
      expect(
        expandUserHomeModelPath('~', homeDirectory: '/Users/aba'),
        '/Users/aba',
      );
      expect(
        expandUserHomeModelPath(
          '/tmp/gemma-mobile.litertlm',
          homeDirectory: '/Users/aba',
        ),
        '/tmp/gemma-mobile.litertlm',
      );
      expect(
        expandUserHomeModelPath('~/models/gemma-mobile.litertlm'),
        '~/models/gemma-mobile.litertlm',
      );
    });

    test('summarizes model path readiness before actions', () {
      expect(
        modelPathReadinessSummary(
          typedPath: ' ',
          selectedModelPath: null,
          source: ModelSource.huggingFace,
        ),
        'Choose, paste, download, or use a saved model',
      );
      expect(
        modelPathReadinessSummary(
          typedPath: '/tmp/typed.litertlm',
          selectedModelPath: '/tmp/selected.onnx',
          source: ModelSource.local,
        ),
        'Typed path pending apply: typed.litertlm (litert); '
        'Import sandbox resolves local model and sidecars',
      );
      expect(
        modelPathReadinessSummary(
          typedPath: '',
          selectedModelPath: '/tmp/selected.onnx',
          source: ModelSource.huggingFace,
        ),
        'Selected path: selected.onnx (onnx); remote cache artifact',
      );
      expect(
        modelPathReadinessSummary(
          typedPath: '   ',
          selectedModelPath: '/tmp/selected.onnx',
          source: ModelSource.local,
          emptyTypedPathClearsSelected: true,
        ),
        'Typed path pending clear: selected.onnx will be cleared',
      );
      expect(
        modelPathReadinessSummary(
          typedPath: '',
          selectedModelPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
          source: ModelSource.huggingFace,
        ),
        'Selected path: model.litertlm (litert); '
        'Import sandbox copies for file access',
      );
      expect(
        modelPathReadinessSummary(
          typedPath: '',
          selectedModelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/model.litertlm',
          source: ModelSource.local,
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        'Selected path: model.litertlm (litert); ready in app sandbox',
      );
      expect(
        modelPathReadinessSummary(
          typedPath: '',
          selectedModelPath: 'memory://example-model',
          source: ModelSource.local,
        ),
        'Selected path: memory demo model',
      );
    });

    test('detects paths already inside the app sandbox import root', () {
      expect(
        isModelPathInAppSandbox(
          modelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/model.litertlm',
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isTrue,
      );
      expect(
        isModelPathInAppSandbox(
          modelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/nested/model.onnx',
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isTrue,
      );
      expect(
        isModelPathInAppSandbox(
          modelPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isFalse,
      );
      expect(
        isModelPathInAppSandbox(
          modelPath: 'memory://example-model',
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isFalse,
      );
      expect(
        selectedModelPathInAppSandbox(
          typedPath: '',
          selectedModelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/model.litertlm',
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isTrue,
      );
      expect(
        selectedModelPathInAppSandbox(
          typedPath: '/tmp/pending.onnx',
          selectedModelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/model.litertlm',
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isFalse,
      );
      expect(
        selectedModelPathNeedsSandboxImport(
          typedPath: '',
          selectedModelPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
          source: ModelSource.huggingFace,
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isTrue,
      );
      expect(
        selectedModelPathNeedsSandboxImport(
          typedPath: '/tmp/pending.onnx',
          selectedModelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/model.litertlm',
          source: ModelSource.huggingFace,
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isTrue,
      );
      expect(
        selectedModelPathNeedsSandboxImport(
          typedPath: '',
          selectedModelPath:
              '/Users/aba/AppSupport/aqli_edge/local_models/model.litertlm',
          source: ModelSource.local,
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isFalse,
      );
      expect(
        selectedModelPathNeedsSandboxImport(
          typedPath: '',
          selectedModelPath: '/tmp/remote-cache/model.litertlm',
          source: ModelSource.huggingFace,
          localImportRootPath: '/Users/aba/AppSupport/aqli_edge/local_models',
        ),
        isFalse,
      );
    });

    test('selects source overrides for pending typed model paths', () {
      expect(
        sourceOverrideForPendingTypedModelPath(
          typedPath: ' /tmp/typed.litertlm ',
          selectedModelPath: '/tmp/selected.onnx',
          currentSource: ModelSource.huggingFace,
        ),
        ModelSource.local,
      );
      expect(
        sourceOverrideForPendingTypedModelPath(
          typedPath: ' litert-community/model ',
          selectedModelPath: '/tmp/selected.onnx',
          currentSource: ModelSource.huggingFace,
        ),
        ModelSource.huggingFace,
      );
      expect(
        sourceOverrideForPendingTypedModelPath(
          typedPath: ' /tmp/selected.onnx ',
          selectedModelPath: '/tmp/selected.onnx',
          currentSource: ModelSource.local,
        ),
        isNull,
      );
    });

    test('falls back to memory model path for run defaults', () {
      expect(
        selectedModelPathOrDefault(
          typedPath: ' /tmp/typed.litertlm ',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        '/tmp/typed.litertlm',
      );
      expect(
        selectedModelPathOrDefault(
          typedPath: '   ',
          selectedModelPath: ' /tmp/selected.onnx ',
        ),
        '/tmp/selected.onnx',
      );
      expect(
        selectedModelPathOrDefault(typedPath: ' ', selectedModelPath: null),
        model_uri.defaultMemoryModelPath,
      );

      final defaultTarget = nativeModelPathActionTarget(
        typedPath: ' ',
        selectedModelPath: null,
      );
      expect(defaultTarget.explicitPath, isNull);
      expect(defaultTarget.requestedPath, model_uri.defaultMemoryModelPath);
      expect(defaultTarget.usesDefaultMemoryModel, isTrue);
      expect(defaultTarget.requestsMemoryModel, isTrue);

      final typedTarget = nativeModelPathActionTarget(
        typedPath: ' /tmp/typed.litertlm ',
        selectedModelPath: '/tmp/selected.onnx',
      );
      expect(typedTarget.explicitPath, '/tmp/typed.litertlm');
      expect(typedTarget.requestedPath, '/tmp/typed.litertlm');
      expect(typedTarget.usesDefaultMemoryModel, isFalse);
      expect(typedTarget.requestsMemoryModel, isFalse);
    });

    test('plans sandbox import actions before touching files', () {
      final pendingClear = sandboxModelImportAction(
        typedPath: ' ',
        selectedModelPath: '/tmp/selected.onnx',
        currentSource: ModelSource.local,
        localImportRootPath: '/tmp/cache',
      );
      expect(pendingClear.canImport, isFalse);
      expect(pendingClear.blockMessage, modelPathClearPendingMessage);

      final noSelection = sandboxModelImportAction(
        typedPath: ' ',
        selectedModelPath: null,
        currentSource: ModelSource.local,
        localImportRootPath: '/tmp/cache',
      );
      expect(noSelection.canImport, isFalse);
      expect(noSelection.blockMessage, sandboxImportUnavailableMessage);

      final alreadyReady = sandboxModelImportAction(
        typedPath: ' /tmp/cache/model.litertlm ',
        selectedModelPath: null,
        currentSource: ModelSource.local,
        localImportRootPath: '/tmp/cache',
      );
      expect(alreadyReady.canImport, isFalse);
      expect(alreadyReady.blockMessage, sandboxImportAlreadyReadyMessage);

      final ready = sandboxModelImportAction(
        typedPath: ' /Users/aba/Downloads/model.litertlm ',
        selectedModelPath: '/tmp/selected.onnx',
        currentSource: ModelSource.huggingFace,
        localImportRootPath: '/tmp/cache',
      );
      expect(ready.canImport, isTrue);
      expect(ready.modelPath, '/Users/aba/Downloads/model.litertlm');
      expect(ready.sourceOverride, ModelSource.local);
      expect(ready.blockMessage, isNull);
    });

    test('reports whether actions have a usable model path', () {
      expect(
        hasSelectedModelPathForAction(
          typedPath: '   ',
          selectedModelPath: null,
        ),
        isFalse,
      );
      expect(
        hasSelectedModelPathForAction(
          typedPath: '   ',
          selectedModelPath: ' /tmp/selected.onnx ',
        ),
        isTrue,
      );
      expect(
        hasSelectedModelPathForAction(
          typedPath: ' /tmp/typed.litertlm ',
          selectedModelPath: null,
        ),
        isTrue,
      );
      expect(
        hasPendingModelPathChange(typedPath: '   ', selectedModelPath: null),
        isFalse,
      );
      expect(
        hasPendingModelPathChange(
          typedPath: '   ',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        isTrue,
      );
      expect(
        hasPendingModelPathChange(
          typedPath: ' /tmp/selected.onnx ',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        isFalse,
      );
      expect(
        hasPendingModelPathChange(
          typedPath: '/tmp/typed.litertlm',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        isTrue,
      );
      expect(
        hasPendingModelPathClear(
          typedPath: '   ',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        isTrue,
      );
      expect(
        hasPendingModelPathClear(typedPath: '   ', selectedModelPath: null),
        isFalse,
      );
      expect(
        hasPendingModelPathClear(
          typedPath: '/tmp/typed.litertlm',
          selectedModelPath: '/tmp/selected.onnx',
        ),
        isFalse,
      );
    });

    test('promotes external Aqli model paths to local source', () {
      final aqliPath = p.join(
        '/Users',
        'aba',
        '.aqli',
        'models',
        'blobs',
        'm.litertlm',
      );

      expect(
        sourceForResolvedModelPath(
          currentSource: ModelSource.huggingFace,
          resolvedPath: aqliPath,
        ),
        ModelSource.local,
      );
      expect(
        sourceForResolvedModelPath(
          currentSource: ModelSource.huggingFace,
          resolvedPath: '/tmp/m.litertlm',
        ),
        ModelSource.huggingFace,
      );
      expect(
        sourceForResolvedModelPath(
          currentSource: ModelSource.local,
          resolvedPath: '/tmp/m.litertlm',
        ),
        ModelSource.local,
      );
    });

    test('decides whether native import is needed for resolved models', () {
      final aqliPath = p.join(
        '/Users',
        'aba',
        '.aqli',
        'models',
        'blobs',
        'm.litertlm',
      );

      expect(
        shouldImportResolvedModelForNative(
          source: ModelSource.local,
          resolvedPath: model_uri.defaultMemoryModelPath,
        ),
        isFalse,
      );
      expect(
        shouldImportResolvedModelForNative(
          source: ModelSource.local,
          resolvedPath: '/tmp/m.litertlm',
        ),
        isTrue,
      );
      expect(
        shouldImportResolvedModelForNative(
          source: ModelSource.huggingFace,
          resolvedPath: aqliPath,
        ),
        isTrue,
      );
      expect(
        shouldImportResolvedModelForNative(
          source: ModelSource.huggingFace,
          resolvedPath: '/tmp/m.litertlm',
        ),
        isFalse,
      );
    });

    test('describes native model path after optional sandbox import', () {
      final unchanged = nativeModelPathState(
        inputPath: '/tmp/model.litertlm',
        resolvedPath: '/tmp/model.litertlm',
        importedPath: '/tmp/model.litertlm',
        resolvedSource: ModelSource.huggingFace,
      );
      final imported = nativeModelPathState(
        inputPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        resolvedPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        importedPath: '/app/support/model.litertlm',
        resolvedSource: ModelSource.huggingFace,
      );

      expect(unchanged.source, ModelSource.huggingFace);
      expect(unchanged.wasImportedForNative, isFalse);
      expect(imported.source, ModelSource.local);
      expect(imported.wasImportedForNative, isTrue);
    });

    test('formats local folder and typed path model logs', () {
      final folder = nativeModelPathState(
        inputPath: '/models/gemma',
        resolvedPath: '/models/gemma/gemma.litertlm',
        importedPath: '/models/gemma/gemma.litertlm',
        resolvedSource: ModelSource.local,
      );
      final typed = nativeModelPathState(
        inputPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        resolvedPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        importedPath: '/app/support/model.litertlm',
        resolvedSource: ModelSource.local,
      );

      expect(localModelFolderLogLines(folder), [
        'Resolved model folder to primary file: /models/gemma/gemma.litertlm',
      ]);
      expect(localModelFileLogLines(typed), [
        'Selected local model: /Users/aba/.aqli/models/blobs/model.litertlm',
      ]);
      expect(typedModelPathLogLines(typed), [
        'Typed model path imported for native runtime: /app/support/model.litertlm',
        'Applied typed model path: /Users/aba/.aqli/models/blobs/model.litertlm',
      ]);
      expect(sandboxImportLogLines(typed), [
        'Imported model into app sandbox: /app/support/model.litertlm',
      ]);
      expect(
        sandboxImportResultMessage(typed),
        'Imported sandbox model: model.litertlm',
      );
      expect(sandboxImportLogLines(folder), [
        'Resolved sandbox import path to: /models/gemma/gemma.litertlm',
        'Model already ready for app sandbox: /models/gemma/gemma.litertlm',
      ]);
      expect(sandboxImportResultMessage(folder), 'Model ready: gemma.litertlm');
    });

    test('promotes selected native actions to the resolved sandbox path', () {
      final imported = nativeModelPathState(
        inputPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        resolvedPath: '/Users/aba/.aqli/models/blobs/model.litertlm',
        importedPath: '/app/support/model.litertlm',
        resolvedSource: ModelSource.local,
      );
      final unchanged = nativeModelPathState(
        inputPath: '/app/support/model.litertlm',
        resolvedPath: '/app/support/model.litertlm',
        importedPath: '/app/support/model.litertlm',
        resolvedSource: ModelSource.local,
      );

      expect(
        shouldPromoteNativeModelPathSelection(
          selectedModelPath: imported.inputPath,
          state: imported,
        ),
        isTrue,
      );
      expect(
        shouldPromoteNativeModelPathSelection(
          selectedModelPath: unchanged.importedPath,
          state: unchanged,
        ),
        isFalse,
      );
      expect(
        shouldPromoteNativeModelPathSelection(
          selectedModelPath: null,
          state: imported,
        ),
        isFalse,
      );
      expect(
        nativeModelPathPromotedLogLine(imported, reason: 'run'),
        'Using sandbox model for run: /app/support/model.litertlm',
      );
      expect(
        nativeModelPathPromotedLogLine(unchanged, reason: 'model probe'),
        'Using resolved model for model probe: /app/support/model.litertlm',
      );
    });

    test('resolves and imports native model paths for actions', () async {
      final calls = <String>[];

      final result = await resolveNativeModelPathForAction(
        path: '/typed/model-folder',
        reason: 'run',
        currentSource: ModelSource.huggingFace,
        resolvePath: (path) async {
          calls.add('resolve:$path');
          return '/Users/aba/.aqli/models/blobs/model.litertlm';
        },
        importPath: (resolvedPath, {required source, required reason}) async {
          calls.add('import:$resolvedPath:$source:$reason');
          return '/app/support/model.litertlm';
        },
      );

      expect(calls, [
        'resolve:/typed/model-folder',
        'import:/Users/aba/.aqli/models/blobs/model.litertlm:'
            'ModelSource.local:run',
      ]);
      expect(result?.inputPath, '/typed/model-folder');
      expect(
        result?.resolvedPath,
        '/Users/aba/.aqli/models/blobs/model.litertlm',
      );
      expect(result?.importedPath, '/app/support/model.litertlm');
      expect(result?.source, ModelSource.local);
      expect(result?.wasImportedForNative, isTrue);
    });

    test('returns null when native model import is cancelled', () async {
      final result = await resolveNativeModelPathForAction(
        path: '/tmp/model.litertlm',
        reason: 'probe',
        currentSource: ModelSource.huggingFace,
        sourceOverride: ModelSource.local,
        resolvePath: (path) async => path,
        importPath: (resolvedPath, {required source, required reason}) async {
          expect(source, ModelSource.local);
          expect(reason, 'probe');
          return null;
        },
      );

      expect(result, isNull);
    });

    test('requires native model path state for mandatory actions', () {
      final state = nativeModelPathState(
        inputPath: '/tmp/model.litertlm',
        resolvedPath: '/tmp/model.litertlm',
        importedPath: '/tmp/model.litertlm',
        resolvedSource: ModelSource.local,
      );

      expect(requireNativeModelPathState(state), same(state));
      expect(
        () => requireNativeModelPathState(null),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            modelFileAccessNotGrantedMessage,
          ),
        ),
      );
    });
  });

  group('activity logs', () {
    test('appends a timestamped entry without mutating the original list', () {
      final time = DateTime.utc(2026, 5, 25, 10);
      final original = [
        LogEntry(time: time.subtract(const Duration(minutes: 1)), message: 'a'),
      ];

      final next = appendActivityLogEntry(original, 'b', time: time);

      expect(original.length, 1);
      expect(next.map((entry) => entry.message), ['a', 'b']);
      expect(next.last.time, time);
    });

    test('keeps the newest entries within the configured cap', () {
      final base = DateTime.utc(2026, 5, 25);
      final entries = List.generate(
        4,
        (index) => LogEntry(
          time: base.add(Duration(seconds: index)),
          message: '$index',
        ),
      );

      final capped = appendActivityLogEntry(
        entries,
        '4',
        time: base.add(const Duration(seconds: 4)),
        maxEntries: 3,
      );

      expect(capped.map((entry) => entry.message), ['2', '3', '4']);
      expect(
        appendActivityLogEntry(entries, 'ignored', maxEntries: 0),
        isEmpty,
      );
    });

    test('exports log entries with stable timestamps', () {
      final entries = [
        LogEntry(
          time: DateTime.utc(2026, 5, 25, 10, 30, 45),
          message: 'Runtime loaded',
        ),
        LogEntry(
          time: DateTime.utc(2026, 5, 25, 10, 31),
          message: 'Model probe ready',
        ),
      ];

      expect(
        exportActivityLogEntries(entries),
        [
          '2026-05-25T10:30:45.000Z [aqli_edge_example]  Runtime loaded',
          '2026-05-25T10:31:00.000Z [aqli_edge_example]  Model probe ready',
        ].join('\n'),
      );
      expect(
        formatActivityLogEntryForExport(entries.first, source: ''),
        '2026-05-25T10:30:45.000Z  Runtime loaded',
      );
      expect(exportActivityLogEntries(const []), isEmpty);
    });

    test('redacts exported log entries on request', () {
      final entries = [
        LogEntry(
          time: DateTime.utc(2026, 5, 25, 10, 30, 45),
          message:
              'Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz tokenizer=ready',
        ),
        LogEntry(
          time: DateTime.utc(2026, 5, 25, 10, 31),
          message: 'api_key=secret-api-key',
        ),
      ];

      final raw = exportActivityLogEntries(entries);
      final redacted = exportActivityLogEntries(entries, redactSecrets: true);

      expect(raw, contains('hf_abcdefghijklmnopqrstuvwxyz'));
      expect(raw, contains('secret-api-key'));
      expect(redacted, isNot(contains('hf_abcdefghijklmnopqrstuvwxyz')));
      expect(redacted, isNot(contains('secret-api-key')));
      expect(redacted, contains('Authorization: Bearer [redacted]'));
      expect(redacted, contains('api_key=[redacted]'));
      expect(redacted, contains('tokenizer=ready'));
    });

    test('formats copy and clear action messages', () {
      expect(activityLogCopiedMessage(1), 'Copied 1 log entry');
      expect(activityLogCopiedMessage(2), 'Copied 2 log entries');
      expect(
        activityLogCopiedMessage(1, redacted: true),
        'Copied 1 redacted log entry',
      );
      expect(
        activityLogCopiedMessage(2, redacted: true),
        'Copied 2 redacted log entries',
      );
      expect(activityLogClearedMessage, 'Activity log cleared');
      expect(activityLogCopyFailedMessage, 'Could not copy activity log');
    });
  });

  group('chat messages', () {
    test('appends a timestamped chat message without mutating original', () {
      final time = DateTime.utc(2026, 5, 25, 11);
      final original = [
        ChatMessage(
          role: 'user',
          text: 'hello',
          createdAt: time.subtract(const Duration(minutes: 1)),
        ),
      ];

      final next = appendChatMessage(
        original,
        role: 'assistant',
        text: 'hi',
        createdAt: time,
      );

      expect(original.length, 1);
      expect(next.map((message) => message.role), ['user', 'assistant']);
      expect(next.last.text, 'hi');
      expect(next.last.createdAt, time);
    });

    test('creates a single chat message with the supplied timestamp', () {
      final time = DateTime.utc(2026, 5, 25, 12);
      final message = chatMessage(
        role: 'error',
        text: 'failed',
        createdAt: time,
      );

      expect(message.role, 'error');
      expect(message.text, 'failed');
      expect(message.createdAt, time);
    });

    test('exports chat messages with timestamps and roles', () {
      final messages = [
        ChatMessage(
          role: 'user',
          text: 'where is Indonesia?',
          createdAt: DateTime.utc(2026, 5, 25, 10, 30, 45),
        ),
        ChatMessage(
          role: 'transcript',
          text: 'hello edge',
          createdAt: DateTime.utc(2026, 5, 25, 10, 31, 10),
        ),
      ];

      expect(
        exportChatMessages(messages),
        '2026-05-25T10:30:45.000Z  USER\n'
        'where is Indonesia?\n\n'
        '2026-05-25T10:31:10.000Z  TRANSCRIPT\n'
        'hello edge',
      );
      expect(chatHistoryCopiedMessage(1), 'Copied 1 chat message');
      expect(chatHistoryCopiedMessage(2), 'Copied 2 chat messages');
      expect(
        chatHistoryCopiedMessage(1, redacted: true),
        'Copied 1 redacted chat message',
      );
      expect(
        chatHistoryCopiedMessage(2, redacted: true),
        'Copied 2 redacted chat messages',
      );
      expect(chatHistoryCopyFailedMessage, 'Could not copy chat');
      expect(exportChatMessages(const []), isEmpty);
    });

    test('redacts exported chat messages on request', () {
      final messages = [
        ChatMessage(
          role: 'user',
          text:
              'Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz tokenizer=ready',
          createdAt: DateTime.utc(2026, 5, 25, 10, 30, 45),
        ),
        ChatMessage(
          role: 'assistant',
          text: 'api_key=secret-api-key',
          createdAt: DateTime.utc(2026, 5, 25, 10, 31),
        ),
      ];

      final raw = exportChatMessages(messages);
      final redacted = exportChatMessages(messages, redactSecrets: true);

      expect(raw, contains('hf_abcdefghijklmnopqrstuvwxyz'));
      expect(raw, contains('secret-api-key'));
      expect(redacted, isNot(contains('hf_abcdefghijklmnopqrstuvwxyz')));
      expect(redacted, isNot(contains('secret-api-key')));
      expect(redacted, contains('Authorization: Bearer [redacted]'));
      expect(redacted, contains('api_key=[redacted]'));
      expect(redacted, contains('tokenizer=ready'));
    });
  });

  group('stt audio files', () {
    test('normalizes file urls and home-relative paths', () {
      expect(
        normalizedSttAudioPath(' file:///tmp/hello%20edge.wav '),
        '/tmp/hello edge.wav',
      );
      expect(
        expandedSttAudioPath('~/voice.wav', homeDirectory: '/Users/tester'),
        '/Users/tester/voice.wav',
      );
      expect(sttAudioImportRootDirectoryName, 'stt_audio');
      expect(
        sttAudioImportRootDirectory(Directory('/app/support')).path,
        p.join('/app/support', 'aqli_edge', 'stt_audio'),
      );
      expect(activeSttAudioImportCachePreservePath(''), isNull);
      expect(
        activeSttAudioImportCachePreservePath(
          '~/voice.wav',
          homeDirectory: '/Users/tester',
        ),
        '/Users/tester/voice.wav',
      );
      expect(
        activeSttAudioImportCachePreservePath('file:///tmp/voice%201.wav'),
        '/tmp/voice 1.wav',
      );
    });

    test('validates selected speech audio paths before native runs', () async {
      final tempDir = await Directory.systemTemp.createTemp('aqli_edge_stt_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final audio = File(p.join(tempDir.path, 'voice.wav'));
      await audio.writeAsBytes([0, 1, 2, 3]);

      expect(
        sttAudioPathState(runMode: RunMode.text, audioPath: '').blockReason,
        isNull,
      );
      expect(
        sttAudioPathState(runMode: RunMode.stt, audioPath: '').blockReason,
        'Choose an audio file',
      );
      expect(
        sttAudioPathState(
          runMode: RunMode.stt,
          audioPath: p.join(tempDir.path, 'missing.wav'),
        ).blockReason,
        'Audio file does not exist',
      );
      expect(
        sttAudioPathState(
          runMode: RunMode.stt,
          audioPath: p.join(tempDir.path, 'notes.txt'),
          fileExists: (_) => true,
          directoryExists: (_) => false,
        ).blockReason,
        'Choose a supported speech audio file',
      );
      expect(
        sttAudioPathState(
          runMode: RunMode.stt,
          audioPath: tempDir.path,
        ).blockReason,
        'Choose an audio file',
      );

      final ready = sttAudioPathState(
        runMode: RunMode.stt,
        audioPath: audio.path,
      );
      expect(ready.ready, isTrue);
      expect(ready.path, audio.path);
      expect(ready.fileSizeBytes, 4);
      expect(ready.status, 'Ready: voice.wav (4 B)');

      final webm = sttAudioPathState(
        runMode: RunMode.stt,
        audioPath: p.join(tempDir.path, 'voice.webm'),
        fileExists: (_) => true,
        directoryExists: (_) => false,
        fileLength: (_) => 1536,
      );
      expect(webm.ready, isTrue);
      expect(webm.status, 'Ready: voice.webm (1.5 KiB)');

      expect(formatSttAudioFileSize(2 * 1024 * 1024), '2.0 MiB');
    });

    test('describes STT audio sandbox readiness for native runs', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_stt_ready_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final importRoot = Directory(p.join(tempDir.path, 'stt_audio'));
      final external = File(p.join(tempDir.path, 'external.wav'));
      final sandboxed = File(p.join(importRoot.path, 'clip', 'clip.wav'));
      await external.writeAsBytes([0, 1]);
      await sandboxed.parent.create(recursive: true);
      await sandboxed.writeAsBytes([0, 1, 2]);

      final externalState = sttAudioPathState(
        runMode: RunMode.stt,
        audioPath: external.path,
        sttAudioImportRootPath: importRoot.path,
      );
      final sandboxedState = sttAudioPathState(
        runMode: RunMode.stt,
        audioPath: sandboxed.path,
        sttAudioImportRootPath: importRoot.path,
      );

      expect(externalState.ready, isTrue);
      expect(externalState.readyInAppSandbox, isFalse);
      expect(externalState.willImportForNative, isTrue);
      expect(
        externalState.status,
        'Ready: external.wav (2 B). Will import before native STT',
      );
      expect(sandboxedState.ready, isTrue);
      expect(sandboxedState.readyInAppSandbox, isTrue);
      expect(sandboxedState.willImportForNative, isFalse);
      expect(sandboxedState.status, 'Ready in app sandbox: clip.wav (3 B)');
    });

    test('formats selected STT audio log lines', () {
      expect(
        sttAudioSelectionLogLines(
          selectedPath: '/audio/voice.wav',
          importedPath: '/audio/voice.wav',
        ),
        ['Selected STT audio: /audio/voice.wav'],
      );
      expect(
        sttAudioSelectionLogLines(
          selectedPath: '/audio/voice.wav',
          importedPath: '/app/support/stt/voice.wav',
        ),
        [
          'Selected STT audio: /audio/voice.wav',
          'STT audio ready in app sandbox: /app/support/stt/voice.wav',
        ],
      );
    });

    test('imports selected speech audio into app support storage', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_stt_import_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final source = File(p.join(tempDir.path, 'Voice memo!.webm'));
      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      await source.writeAsBytes([0, 1, 2, 3, 4]);

      final logs = <String>[];
      final first = await importSttAudioFileIfNeeded(
        source: source,
        importRoot: importRoot,
        onLog: logs.add,
      );
      final second = await importSttAudioFileIfNeeded(
        source: source,
        importRoot: importRoot,
        onLog: logs.add,
      );
      final alreadySandboxed = await importSttAudioFileIfNeeded(
        source: first.file,
        importRoot: importRoot,
        onLog: logs.add,
      );

      final importDirectoryName = safeImportedSttAudioDirectoryName(
        source.path,
      );
      expect(importDirectoryName, startsWith('Voice_memo_'));
      expect(importDirectoryName.length, greaterThan('Voice_memo_'.length));
      expect(safeImportedSttAudioFilename(source.path), 'Voice_memo_.webm');
      expect(
        first.file.path,
        p.join(importRoot.path, importDirectoryName, 'Voice_memo_.webm'),
      );
      expect(first.cached, isFalse);
      expect(second.cached, isTrue);
      expect(alreadySandboxed.file.path, first.file.path);
      expect(alreadySandboxed.cached, isTrue);
      expect(
        isSttAudioPathInImportRoot(
          path: first.file.path,
          sttAudioImportRootPath: importRoot.path,
        ),
        isTrue,
      );
      expect(await first.file.readAsBytes(), [0, 1, 2, 3, 4]);
      expect(logs.any((log) => log.startsWith('Imported STT audio:')), isTrue);
      expect(
        logs.any((log) => log.startsWith('Using cached imported STT audio:')),
        isTrue,
      );
    });

    test('prepares selected speech audio for native runtime', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_stt_prepare_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final source = File(p.join(tempDir.path, 'voice.wav'));
      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      final old = await _writeSttCacheEntry(
        importRoot,
        directoryName: 'old',
        filename: 'voice.wav',
        bytes: [9],
        modified: DateTime.utc(2024),
      );
      await source.writeAsBytes([1, 2, 3]);

      final logs = <String>[];
      final result = await prepareSttAudioFileForNative(
        path: source.path,
        importRoot: importRoot,
        maxEntries: 1,
        onLog: logs.add,
      );

      expect(result.imported.cached, isFalse);
      expect(await result.file.readAsBytes(), [1, 2, 3]);
      expect(await old.exists(), isFalse);
      expect(result.cleanup.removedEntries, 1);
      expect(result.cleanup.removedBytes, 1);
      expect(logs.any((log) => log.startsWith('Imported STT audio:')), isTrue);
      expect(logs, contains('STT audio cache cleanup removed 1 entry (1 B)'));
    });

    test(
      'keeps same-named speech audio imports separated by source path',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'aqli_edge_stt_import_collision_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final firstSource = File(p.join(tempDir.path, 'first', 'voice.wav'));
        final secondSource = File(p.join(tempDir.path, 'second', 'voice.wav'));
        final importRoot = Directory(p.join(tempDir.path, 'app_support'));
        await firstSource.parent.create(recursive: true);
        await secondSource.parent.create(recursive: true);
        await firstSource.writeAsBytes([1, 2, 3]);
        await secondSource.writeAsBytes([4, 5, 6]);

        final first = await importSttAudioFileIfNeeded(
          source: firstSource,
          importRoot: importRoot,
        );
        final second = await importSttAudioFileIfNeeded(
          source: secondSource,
          importRoot: importRoot,
        );

        expect(p.basename(first.file.path), 'voice.wav');
        expect(p.basename(second.file.path), 'voice.wav');
        expect(first.file.path, isNot(second.file.path));
        expect(await first.file.readAsBytes(), [1, 2, 3]);
        expect(await second.file.readAsBytes(), [4, 5, 6]);
      },
    );

    test(
      'prunes old STT audio imports while preserving the active file',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'aqli_edge_stt_prune_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final importRoot = Directory(p.join(tempDir.path, 'app_support'));
        final old = await _writeSttCacheEntry(
          importRoot,
          directoryName: 'old',
          filename: 'voice.wav',
          bytes: [1],
          modified: DateTime.utc(2024),
        );
        final middle = await _writeSttCacheEntry(
          importRoot,
          directoryName: 'middle',
          filename: 'voice.wav',
          bytes: [2, 3],
          modified: DateTime.utc(2025),
        );
        final newest = await _writeSttCacheEntry(
          importRoot,
          directoryName: 'newest',
          filename: 'voice.wav',
          bytes: [4, 5, 6],
          modified: DateTime.utc(2026),
        );

        final summary = await inspectSttAudioImportCache(
          importRoot: importRoot,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(summary.totalEntries, 3);
        expect(summary.activeEntries, 2);
        expect(summary.oldEntries, 1);
        expect(summary.totalBytes, 6);
        expect(summary.oldBytes, 2);
        expect(summary.hasOldEntries, isTrue);
        expect(
          sttAudioImportCacheSummaryStatus(summary),
          'STT audio cache: 2 active, 1 old (6 B)',
        );
        expect(canCleanSttAudioImports(null), isTrue);
        expect(canCleanSttAudioImports(summary), isTrue);
        expect(
          sttAudioImportCleanupTooltip(null),
          'Clean old STT audio imports',
        );
        expect(
          sttAudioImportCleanupTooltip(summary),
          'Clean 1 old STT audio entry (2 B)',
        );

        final logs = <String>[];
        final result = await pruneSttAudioImportCache(
          importRoot: importRoot,
          maxEntries: 2,
          preservePath: old.path,
          onLog: logs.add,
        );

        expect(result.totalEntries, 3);
        expect(result.keptEntries, 2);
        expect(result.removedEntries, 1);
        expect(result.removedBytes, 2);
        expect(await old.exists(), isTrue);
        expect(await newest.exists(), isTrue);
        expect(await middle.exists(), isFalse);
        expect(logs, ['STT audio cache cleanup removed 1 entry (2 B)']);
        expect(
          sttAudioImportCacheCleanupSummary(result),
          'STT audio cache cleanup removed 1 entry (2 B)',
        );
        expect(
          sttAudioImportCacheCleanupSummary(
            const SttAudioImportCacheCleanupResult(
              totalEntries: 1,
              keptEntries: 1,
              removedEntries: 0,
              removedBytes: 0,
            ),
          ),
          'STT audio cache cleanup: no old entries found',
        );

        final cleanedSummary = await inspectSttAudioImportCache(
          importRoot: importRoot,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(cleanedSummary.hasOldEntries, isFalse);
        expect(
          sttAudioImportCacheSummaryStatus(cleanedSummary),
          'STT audio cache: 2 active, 0 old (4 B)',
        );
        expect(canCleanSttAudioImports(cleanedSummary), isFalse);
        expect(
          sttAudioImportCleanupTooltip(cleanedSummary),
          'No old STT audio imports',
        );
      },
    );

    test('initializes STT audio import cache on startup', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_stt_init_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      final old = await _writeSttCacheEntry(
        importRoot,
        directoryName: 'old',
        filename: 'voice.wav',
        bytes: [1],
        modified: DateTime.utc(2024),
      );
      final newest = await _writeSttCacheEntry(
        importRoot,
        directoryName: 'newest',
        filename: 'voice.wav',
        bytes: [2, 3],
        modified: DateTime.utc(2026),
      );

      final logs = <String>[];
      final result = await initializeSttAudioImportCache(
        importRoot: importRoot,
        maxEntries: 1,
        onLog: logs.add,
      );

      expect(result.removedEntries, 1);
      expect(result.removedBytes, 1);
      expect(await old.exists(), isFalse);
      expect(await newest.exists(), isTrue);
      expect(logs, ['STT audio cache cleanup removed 1 entry (1 B)']);
      expect(
        sttAudioImportRootUnavailableLogLine('permission denied'),
        'STT audio import root unavailable: permission denied',
      );
    });
  });

  group('vision image files', () {
    test('normalizes file urls, home-relative paths, and run prompts', () {
      expect(
        normalizedVisionImagePath(' file:///tmp/hello%20edge.png '),
        '/tmp/hello edge.png',
      );
      expect(
        expandedVisionImagePath('~/frame.png', homeDirectory: '/Users/tester'),
        '/Users/tester/frame.png',
      );
      expect(visionImageImportRootDirectoryName, 'vision_images');
      expect(
        visionImageImportRootDirectory(Directory('/app/support')).path,
        p.join('/app/support', 'aqli_edge', 'vision_images'),
      );
      expect(activeVisionImageImportCachePreservePath(''), isNull);
      expect(
        activeVisionImageImportCachePreservePath(
          '~/frame.png',
          homeDirectory: '/Users/tester',
        ),
        '/Users/tester/frame.png',
      );
      expect(
        activeVisionImageImportCachePreservePath('file:///tmp/frame%201.png'),
        '/tmp/frame 1.png',
      );
      expect(
        visionPromptForRun(
          prompt: 'What is shown?',
          imagePath: '/tmp/frame.png',
        ),
        'image: /tmp/frame.png\nprompt: What is shown?',
      );
      expect(
        visionUserChatText(prompt: 'Describe it', imagePath: '/tmp/frame.png'),
        'Analyze image: frame.png\nDescribe it',
      );
    });

    test('validates selected image paths before native runs', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_vision_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final image = File(p.join(tempDir.path, 'frame.png'));
      await image.writeAsBytes([0, 1, 2, 3]);

      expect(
        visionImagePathState(runMode: RunMode.text, imagePath: '').blockReason,
        isNull,
      );
      expect(
        visionImagePathState(
          runMode: RunMode.vision,
          imagePath: '',
        ).blockReason,
        'Choose an image file',
      );
      expect(
        visionImagePathState(
          runMode: RunMode.vision,
          imagePath: p.join(tempDir.path, 'missing.png'),
        ).blockReason,
        'Image file does not exist',
      );
      expect(
        visionImagePathState(
          runMode: RunMode.vision,
          imagePath: p.join(tempDir.path, 'notes.txt'),
          fileExists: (_) => true,
          directoryExists: (_) => false,
        ).blockReason,
        'Choose a supported image file',
      );
      expect(
        visionImagePathState(
          runMode: RunMode.vision,
          imagePath: tempDir.path,
        ).blockReason,
        'Choose an image file',
      );

      final ready = visionImagePathState(
        runMode: RunMode.vision,
        imagePath: image.path,
      );
      expect(ready.ready, isTrue);
      expect(ready.path, image.path);
      expect(ready.fileSizeBytes, 4);
      expect(ready.status, 'Ready: frame.png (4 B)');

      final webp = visionImagePathState(
        runMode: RunMode.vision,
        imagePath: p.join(tempDir.path, 'frame.webp'),
        fileExists: (_) => true,
        directoryExists: (_) => false,
        fileLength: (_) => 1536,
      );
      expect(webp.ready, isTrue);
      expect(webp.status, 'Ready: frame.webp (1.5 KB)');
    });

    test('describes image sandbox readiness for native runs', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_vision_ready_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final importRoot = Directory(p.join(tempDir.path, 'vision_images'));
      final external = File(p.join(tempDir.path, 'external.png'));
      final sandboxed = File(p.join(importRoot.path, 'frame', 'frame.png'));
      await external.writeAsBytes([0, 1]);
      await sandboxed.parent.create(recursive: true);
      await sandboxed.writeAsBytes([0, 1, 2]);

      final externalState = visionImagePathState(
        runMode: RunMode.vision,
        imagePath: external.path,
        visionImageImportRootPath: importRoot.path,
      );
      final sandboxedState = visionImagePathState(
        runMode: RunMode.vision,
        imagePath: sandboxed.path,
        visionImageImportRootPath: importRoot.path,
      );

      expect(externalState.ready, isTrue);
      expect(externalState.readyInAppSandbox, isFalse);
      expect(externalState.willImportForNative, isTrue);
      expect(
        externalState.status,
        'Ready: external.png (2 B). Will import before native Vision',
      );
      expect(sandboxedState.ready, isTrue);
      expect(sandboxedState.readyInAppSandbox, isTrue);
      expect(sandboxedState.willImportForNative, isFalse);
      expect(sandboxedState.status, 'Ready in app sandbox: frame.png (3 B)');
    });

    test('formats selected Vision image log lines', () {
      expect(
        visionImageSelectionLogLines(
          selectedPath: '/images/frame.png',
          importedPath: '/images/frame.png',
        ),
        ['Selected Vision image: /images/frame.png'],
      );
      expect(
        visionImageSelectionLogLines(
          selectedPath: '/images/frame.png',
          importedPath: '/app/support/vision/frame.png',
        ),
        [
          'Selected Vision image: /images/frame.png',
          'Vision image ready in app sandbox: /app/support/vision/frame.png',
        ],
      );
    });

    test('imports selected images into app support storage', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_vision_import_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final source = File(p.join(tempDir.path, 'Vision frame!.png'));
      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      await source.writeAsBytes([0, 1, 2, 3, 4]);

      final logs = <String>[];
      final first = await importVisionImageFileIfNeeded(
        source: source,
        importRoot: importRoot,
        onLog: logs.add,
      );
      final second = await importVisionImageFileIfNeeded(
        source: source,
        importRoot: importRoot,
        onLog: logs.add,
      );
      final alreadySandboxed = await importVisionImageFileIfNeeded(
        source: first.file,
        importRoot: importRoot,
        onLog: logs.add,
      );

      final importDirectoryName = safeImportedVisionImageDirectoryName(
        source.path,
      );
      expect(importDirectoryName, startsWith('Vision_frame_'));
      expect(importDirectoryName.length, greaterThan('Vision_frame_'.length));
      expect(safeImportedVisionImageFilename(source.path), 'Vision_frame_.png');
      expect(
        first.file.path,
        p.join(importRoot.path, importDirectoryName, 'Vision_frame_.png'),
      );
      expect(first.cached, isFalse);
      expect(second.cached, isTrue);
      expect(alreadySandboxed.file.path, first.file.path);
      expect(alreadySandboxed.cached, isTrue);
      expect(
        isVisionImagePathInImportRoot(
          path: first.file.path,
          visionImageImportRootPath: importRoot.path,
        ),
        isTrue,
      );
      expect(await first.file.readAsBytes(), [0, 1, 2, 3, 4]);
      expect(
        logs.any((log) => log.startsWith('Imported Vision image:')),
        isTrue,
      );
      expect(
        logs.any(
          (log) => log.startsWith('Using cached imported Vision image:'),
        ),
        isTrue,
      );
    });

    test('prepares selected image for native runtime', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_vision_prepare_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final source = File(p.join(tempDir.path, 'frame.png'));
      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      final old = await _writeVisionCacheEntry(
        importRoot,
        directoryName: 'old',
        filename: 'frame.png',
        bytes: [9],
        modified: DateTime.utc(2024),
      );
      await source.writeAsBytes([1, 2, 3]);

      final logs = <String>[];
      final result = await prepareVisionImageFileForNative(
        path: source.path,
        importRoot: importRoot,
        maxEntries: 1,
        onLog: logs.add,
      );

      expect(result.imported.cached, isFalse);
      expect(await result.file.readAsBytes(), [1, 2, 3]);
      expect(await old.exists(), isFalse);
      expect(result.cleanup.removedEntries, 1);
      expect(result.cleanup.removedBytes, 1);
      expect(
        logs.any((log) => log.startsWith('Imported Vision image:')),
        isTrue,
      );
      expect(
        logs,
        contains('Vision image cache cleanup removed 1 entry (1 B)'),
      );
    });

    test('keeps same-named image imports separated by source path', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_vision_import_collision_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final firstSource = File(p.join(tempDir.path, 'first', 'frame.png'));
      final secondSource = File(p.join(tempDir.path, 'second', 'frame.png'));
      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      await firstSource.parent.create(recursive: true);
      await secondSource.parent.create(recursive: true);
      await firstSource.writeAsBytes([1, 2, 3]);
      await secondSource.writeAsBytes([4, 5, 6]);

      final first = await importVisionImageFileIfNeeded(
        source: firstSource,
        importRoot: importRoot,
      );
      final second = await importVisionImageFileIfNeeded(
        source: secondSource,
        importRoot: importRoot,
      );

      expect(p.basename(first.file.path), 'frame.png');
      expect(p.basename(second.file.path), 'frame.png');
      expect(first.file.path, isNot(second.file.path));
      expect(await first.file.readAsBytes(), [1, 2, 3]);
      expect(await second.file.readAsBytes(), [4, 5, 6]);
    });

    test(
      'prunes old Vision image imports while preserving the active file',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'aqli_edge_vision_prune_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final importRoot = Directory(p.join(tempDir.path, 'app_support'));
        final old = await _writeVisionCacheEntry(
          importRoot,
          directoryName: 'old',
          filename: 'frame.png',
          bytes: [1],
          modified: DateTime.utc(2024),
        );
        final middle = await _writeVisionCacheEntry(
          importRoot,
          directoryName: 'middle',
          filename: 'frame.png',
          bytes: [2, 3],
          modified: DateTime.utc(2025),
        );
        final newest = await _writeVisionCacheEntry(
          importRoot,
          directoryName: 'newest',
          filename: 'frame.png',
          bytes: [4, 5, 6],
          modified: DateTime.utc(2026),
        );

        final summary = await inspectVisionImageImportCache(
          importRoot: importRoot,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(summary.totalEntries, 3);
        expect(summary.activeEntries, 2);
        expect(summary.oldEntries, 1);
        expect(summary.totalBytes, 6);
        expect(summary.oldBytes, 2);
        expect(summary.hasOldEntries, isTrue);
        expect(
          visionImageImportCacheSummaryStatus(summary),
          'Vision image cache: 2 active, 1 old (6 B)',
        );
        expect(canCleanVisionImageImports(null), isTrue);
        expect(canCleanVisionImageImports(summary), isTrue);
        expect(
          visionImageImportCleanupTooltip(null),
          'Clean old Vision image imports',
        );
        expect(
          visionImageImportCleanupTooltip(summary),
          'Clean 1 old Vision image entry (2 B)',
        );

        final logs = <String>[];
        final result = await pruneVisionImageImportCache(
          importRoot: importRoot,
          maxEntries: 2,
          preservePath: old.path,
          onLog: logs.add,
        );

        expect(result.totalEntries, 3);
        expect(result.keptEntries, 2);
        expect(result.removedEntries, 1);
        expect(result.removedBytes, 2);
        expect(await old.exists(), isTrue);
        expect(await newest.exists(), isTrue);
        expect(await middle.exists(), isFalse);
        expect(logs, ['Vision image cache cleanup removed 1 entry (2 B)']);
        expect(
          visionImageImportCacheCleanupSummary(result),
          'Vision image cache cleanup removed 1 entry (2 B)',
        );
        expect(
          visionImageImportCacheCleanupSummary(
            const VisionImageImportCacheCleanupResult(
              totalEntries: 1,
              keptEntries: 1,
              removedEntries: 0,
              removedBytes: 0,
            ),
          ),
          'Vision image cache cleanup: no old entries found',
        );

        final cleanedSummary = await inspectVisionImageImportCache(
          importRoot: importRoot,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(cleanedSummary.hasOldEntries, isFalse);
        expect(
          visionImageImportCacheSummaryStatus(cleanedSummary),
          'Vision image cache: 2 active, 0 old (4 B)',
        );
        expect(canCleanVisionImageImports(cleanedSummary), isFalse);
        expect(
          visionImageImportCleanupTooltip(cleanedSummary),
          'No old Vision image imports',
        );
      },
    );

    test('initializes Vision image import cache on startup', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aqli_edge_vision_init_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final importRoot = Directory(p.join(tempDir.path, 'app_support'));
      final old = await _writeVisionCacheEntry(
        importRoot,
        directoryName: 'old',
        filename: 'frame.png',
        bytes: [1],
        modified: DateTime.utc(2024),
      );
      final newest = await _writeVisionCacheEntry(
        importRoot,
        directoryName: 'newest',
        filename: 'frame.png',
        bytes: [2, 3],
        modified: DateTime.utc(2026),
      );

      final logs = <String>[];
      final result = await initializeVisionImageImportCache(
        importRoot: importRoot,
        maxEntries: 1,
        onLog: logs.add,
      );

      expect(result.removedEntries, 1);
      expect(result.removedBytes, 1);
      expect(await old.exists(), isFalse);
      expect(await newest.exists(), isTrue);
      expect(logs, ['Vision image cache cleanup removed 1 entry (1 B)']);
      expect(
        visionImageImportRootUnavailableLogLine('permission denied'),
        'Vision image import root unavailable: permission denied',
      );
    });
  });

  group('tts audio files', () {
    test('extracts saved and plain audio paths from runtime output', () {
      expect(
        extractTtsAudioPath('Audio saved to: /tmp/output.wav\nAudio details'),
        '/tmp/output.wav',
      );
      expect(
        extractTtsAudioPath('done\nfile:///tmp/voice.mp3\n'),
        '/tmp/voice.mp3',
      );
      expect(extractTtsAudioPath('no audio here'), isNull);
    });

    test(
      'uses requested output path when response does not include one',
      () async {
        final dir = await Directory.systemTemp.createTemp('aqli_edge_tts_');
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final output = File(p.join(dir.path, 'voice.wav'));
        await output.writeAsBytes([0, 1, 2]);

        expect(
          await resolveProducedTtsAudioPath(
            response: 'tts completed',
            requestedPath: output.path,
          ),
          output.path,
        );
      },
    );

    test('describes missing, saved, and playable audio actions', () {
      final missing = ttsAudioActionForResult(
        outputMode: TtsOutputMode.play,
        audioPath: null,
      );
      final saved = ttsAudioActionForResult(
        outputMode: TtsOutputMode.save,
        audioPath: '/tmp/voice.wav',
      );
      final playable = ttsAudioActionForResult(
        outputMode: TtsOutputMode.play,
        audioPath: '/tmp/voice.wav',
      );

      expect(missing.kind, TtsAudioActionKind.missing);
      expect(missing.shouldShowError, isTrue);
      expect(missing.errorMessage, missingTtsAudioMessage);
      expect(
        missing.logLine,
        'TTS runtime did not produce a playable audio file yet',
      );
      expect(saved.kind, TtsAudioActionKind.saved);
      expect(saved.shouldPlay, isFalse);
      expect(saved.logLine, 'TTS audio saved: /tmp/voice.wav');
      expect(playable.kind, TtsAudioActionKind.play);
      expect(playable.shouldPlay, isTrue);
      expect(playable.logLine, 'Playing TTS audio: /tmp/voice.wav');
    });

    test(
      'prunes old generated playback audio without touching other files',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_tts_prune_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final old = await _writeTtsPlaybackCacheFile(
          dir,
          filename: '${ttsPlaybackAudioPrefix}old.wav',
          bytes: [1],
          modified: DateTime.utc(2024),
        );
        final middle = await _writeTtsPlaybackCacheFile(
          dir,
          filename: '${ttsPlaybackAudioPrefix}middle.wav',
          bytes: [2, 3],
          modified: DateTime.utc(2025),
        );
        final newest = await _writeTtsPlaybackCacheFile(
          dir,
          filename: '${ttsPlaybackAudioPrefix}newest.wav',
          bytes: [4, 5, 6],
          modified: DateTime.utc(2026),
        );
        final unrelated = File(p.join(dir.path, 'voice.wav'));
        await unrelated.writeAsBytes([7, 8, 9]);

        final summary = await inspectTtsPlaybackAudioCache(
          directory: dir,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(summary.totalEntries, 3);
        expect(summary.activeEntries, 2);
        expect(summary.oldEntries, 1);
        expect(summary.totalBytes, 6);
        expect(summary.oldBytes, 2);
        expect(summary.hasOldEntries, isTrue);
        expect(
          ttsPlaybackAudioCacheSummaryStatus(summary),
          'TTS playback cache: 2 active, 1 old (6 B)',
        );
        expect(canCleanTtsPlaybackAudioCache(null), isTrue);
        expect(canCleanTtsPlaybackAudioCache(summary), isTrue);
        expect(
          ttsPlaybackAudioCleanupTooltip(null),
          'Clean old TTS playback audio',
        );
        expect(
          ttsPlaybackAudioCleanupTooltip(summary),
          'Clean 1 old TTS playback file (2 B)',
        );

        final logs = <String>[];
        final result = await pruneTtsPlaybackAudioCache(
          directory: dir,
          maxEntries: 2,
          preservePath: old.path,
          onLog: logs.add,
        );

        expect(result.totalEntries, 3);
        expect(result.keptEntries, 2);
        expect(result.removedEntries, 1);
        expect(result.removedBytes, 2);
        expect(await old.exists(), isTrue);
        expect(await newest.exists(), isTrue);
        expect(await middle.exists(), isFalse);
        expect(await unrelated.exists(), isTrue);
        expect(logs, ['TTS playback cache cleanup removed 1 file (2 B)']);
        expect(
          ttsPlaybackAudioCleanupSummary(result),
          'TTS playback cache cleanup removed 1 file (2 B)',
        );
        expect(
          ttsPlaybackAudioCleanupSummary(
            const TtsPlaybackAudioCleanupResult(
              totalEntries: 1,
              keptEntries: 1,
              removedEntries: 0,
              removedBytes: 0,
            ),
          ),
          'TTS playback cache cleanup: no old files found',
        );

        final cleanedSummary = await inspectTtsPlaybackAudioCache(
          directory: dir,
          maxEntries: 2,
          preservePath: old.path,
        );
        expect(cleanedSummary.hasOldEntries, isFalse);
        expect(
          ttsPlaybackAudioCacheSummaryStatus(cleanedSummary),
          'TTS playback cache: 2 active, 0 old (4 B)',
        );
        expect(canCleanTtsPlaybackAudioCache(cleanedSummary), isFalse);
        expect(
          ttsPlaybackAudioCleanupTooltip(cleanedSummary),
          'No old TTS playback audio',
        );
      },
    );
  });
}

Future<File> _writeTtsPlaybackCacheFile(
  Directory directory, {
  required String filename,
  required List<int> bytes,
  required DateTime modified,
}) async {
  await directory.create(recursive: true);
  final file = File(p.join(directory.path, filename));
  await file.writeAsBytes(bytes);
  await file.setLastModified(modified);
  return file;
}

Future<File> _writeSttCacheEntry(
  Directory importRoot, {
  required String directoryName,
  required String filename,
  required List<int> bytes,
  required DateTime modified,
}) async {
  return _writeMediaCacheEntry(
    importRoot,
    directoryName: directoryName,
    filename: filename,
    bytes: bytes,
    modified: modified,
  );
}

Future<File> _writeVisionCacheEntry(
  Directory importRoot, {
  required String directoryName,
  required String filename,
  required List<int> bytes,
  required DateTime modified,
}) async {
  return _writeMediaCacheEntry(
    importRoot,
    directoryName: directoryName,
    filename: filename,
    bytes: bytes,
    modified: modified,
  );
}

Future<File> _writeMediaCacheEntry(
  Directory importRoot, {
  required String directoryName,
  required String filename,
  required List<int> bytes,
  required DateTime modified,
}) async {
  final file = File(p.join(importRoot.path, directoryName, filename));
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes);
  await file.setLastModified(modified);
  return file;
}

Future<File> _writeLocalModelImportCacheEntry(
  Directory importRoot, {
  required String directoryName,
  required String filename,
  required List<int> bytes,
}) async {
  final file = File(p.join(importRoot.path, directoryName, filename));
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes);
  await writeLocalModelImportManifest(
    importedModel: file,
    metadata: LocalModelImportMetadata(
      importedPath: file.path,
      originalPath: p.join('/external', filename),
      bytes: bytes.length,
      cached: false,
      modelFormat: p.extension(filename).replaceFirst('.', ''),
    ),
    importedAt: DateTime.utc(2026, 6, 3),
  );
  return file;
}

Future<int> _testDirectoryByteCount(Directory directory) async {
  var bytes = 0;
  await for (final entity in directory.list(
    recursive: true,
    followLinks: false,
  )) {
    final stat = await entity.stat();
    if (stat.type == FileSystemEntityType.file) {
      bytes += stat.size;
    }
  }
  return bytes;
}

List<int> _tarGzBytes(Map<String, List<int>> entries) {
  final tar = <int>[];
  for (final entry in entries.entries) {
    final header = List<int>.filled(512, 0);
    _writeTarString(header, 0, 100, entry.key);
    _writeTarString(header, 100, 8, '0000644');
    _writeTarString(header, 108, 8, '0000000');
    _writeTarString(header, 116, 8, '0000000');
    _writeTarString(
      header,
      124,
      12,
      entry.value.length.toRadixString(8).padLeft(11, '0'),
    );
    _writeTarString(header, 136, 12, '00000000000');
    for (var index = 148; index < 156; index++) {
      header[index] = 32;
    }
    header[156] = 48;
    _writeTarString(header, 257, 6, 'ustar');
    _writeTarString(header, 263, 2, '00');
    final checksum = header.fold<int>(0, (sum, byte) => sum + byte);
    _writeTarString(header, 148, 6, checksum.toRadixString(8).padLeft(6, '0'));
    header[154] = 0;
    header[155] = 32;

    tar.addAll(header);
    tar.addAll(entry.value);
    final padding = (512 - entry.value.length % 512) % 512;
    tar.addAll(List<int>.filled(padding, 0));
  }
  tar.addAll(List<int>.filled(1024, 0));
  return gzip.encode(tar);
}

void _writeTarString(List<int> target, int start, int length, String value) {
  final bytes = latin1.encode(value);
  final count = bytes.length < length ? bytes.length : length;
  target.setRange(start, start + count, bytes.take(count));
}
