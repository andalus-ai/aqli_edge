import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'src/models/example_models.dart';
import 'src/models/model_file_helpers.dart';
import 'src/runtime/action_guards.dart';
import 'src/runtime/async_request_lifecycle.dart';
import 'src/runtime/chat_action_state.dart';
import 'src/runtime/model_action_state.dart';
import 'src/runtime/model_diagnostics.dart';
import 'src/runtime/model_preparation.dart';
import 'src/runtime/model_summaries.dart';
import 'src/runtime/native_operation_plan_preparation.dart';
import 'src/runtime/native_smoke.dart';
import 'src/runtime/native_smoke_preflight.dart';
import 'src/runtime/native_run_inputs.dart';
import 'src/runtime/run_results.dart';
import 'src/runtime/run_readiness.dart';
import 'src/runtime/runtime_diagnostics.dart';
import 'src/runtime/runtime_labels.dart';
import 'src/services/activity_logs.dart';
import 'src/services/chat_diagnostics.dart';
import 'src/services/chat_defaults.dart';
import 'src/services/chat_messages.dart';
import 'src/services/clipboard_actions.dart';
import 'src/services/diagnostic_redaction.dart';
import 'src/services/download_directories.dart';
import 'src/services/file_picker_type_groups.dart';
import 'src/services/aqli_edge_directory.dart';
import 'src/services/hugging_face_model_client.dart';
import 'src/services/hugging_face_repositories.dart';
import 'src/services/kaggle_models.dart';
import 'src/services/local_model_files.dart';
import 'src/services/media_cache_diagnostics.dart';
import 'src/services/model_library.dart';
import 'src/services/model_paths.dart';
import 'src/services/remote_model_downloads.dart';
import 'src/services/remote_model_manifest.dart';
import 'src/services/remote_model_sources.dart';
import 'src/services/status_messages.dart';
import 'src/services/stt_audio_files.dart';
import 'src/services/support_bundle.dart';
import 'src/services/support_bundle_actions.dart';
import 'src/services/tts_audio_files.dart';
import 'src/services/vision_image_files.dart';
import 'src/widgets/activity_log_section.dart';
import 'src/widgets/adaptive_workbench.dart';
import 'src/widgets/chat_section.dart';
import 'src/widgets/download_directory_choice_dialog.dart';
import 'src/widgets/model_section.dart';
import 'src/widgets/runtime_section.dart';
import 'src/widgets/support_bundle_preview_dialog.dart';

void main() {
  runApp(const AqliEdgeExampleApp());
}

class AqliEdgeExampleApp extends StatelessWidget {
  const AqliEdgeExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff167c80)),
        useMaterial3: true,
      ),
      home: const AqliEdgeHome(),
    );
  }
}

class AqliEdgeHome extends StatefulWidget {
  const AqliEdgeHome({super.key});

  @override
  State<AqliEdgeHome> createState() => _AqliEdgeHomeState();
}

class _AqliEdgeHomeState extends State<AqliEdgeHome> {
  final AqliEdge _aqli = AqliEdge();
  final HuggingFaceModelClient _hfClient = HuggingFaceModelClient();
  final KaggleModelClient _kaggleClient = KaggleModelClient();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final ScrollController _chatScrollController = ScrollController();
  final TextEditingController _promptController = TextEditingController(
    text: defaultPromptText,
  );
  final TextEditingController _hfRepositoryController = TextEditingController(
    text: defaultHuggingFaceModelId,
  );
  final TextEditingController _kaggleHandleController = TextEditingController(
    text: defaultKaggleModelHandle,
  );
  final TextEditingController _kaggleFilePathController =
      TextEditingController();
  final TextEditingController _kaggleCredentialsController =
      TextEditingController();
  final TextEditingController _modelPathController = TextEditingController();
  final TextEditingController _downloadDirectoryController =
      TextEditingController();
  final TextEditingController _hfTokenController = TextEditingController();
  final TextEditingController _voiceController = TextEditingController(
    text: defaultTtsVoice,
  );
  final TextEditingController _sttAudioPathController = TextEditingController();
  final TextEditingController _visionImagePathController =
      TextEditingController();

  String _platformVersion = unknownPlatformVersionStatus;
  AqliEdgeProfile _profile = AqliEdgeProfile.mobileDefault;
  AqliEdgeNativeRuntimeInfo? _nativeInfo;
  AqliEdgeNativeRuntimeHealth? _nativeHealth;
  List<AqliEdgeNativeDelegate> _delegates = const [];
  AqliEdgeModelFormat _selectedFormat = AqliEdgeModelFormat.litert;
  ModelSource _modelSource = ModelSource.huggingFace;
  RunMode _runMode = RunMode.text;
  TtsOutputMode _ttsOutputMode = TtsOutputMode.play;
  int _maxGeneratedTokens = defaultMaxGeneratedTokens;
  AqliEdgeModelProbe? _modelProbe;
  AqliEdgeAdapterDiagnostics? _adapterDiagnostics;
  String? _readinessCacheKey;
  AqliEdgeModelProbe? _readinessCacheProbe;
  AqliEdgeAdapterDiagnostics? _readinessCacheDiagnostics;
  String? _warmModelCacheKey;
  String _warmModelStatus = idleStatus;
  String? _modelPath;
  String? _modelLabel;
  String? _lastLocalModelSourcePath;
  String? _downloadDirectoryPath;
  String _downloadStatus = idleStatus;
  String _remoteCacheStatus = uncheckedStatus;
  String _modelLibraryStatus = modelLibraryLoadingStatus;
  List<ModelLibraryEntry> _modelLibraryEntries = const [];
  String? _selectedEdgeModelDirectoryPath;
  AqliEdgeNativeSmokeTestResult? _lastNativeSmokeTest;
  String? _nativeSmokeError;
  String? _localModelImportRootPath;
  String? _sttAudioImportRootPath;
  String? _visionImageImportRootPath;
  String _localImportStatus = idleStatus;
  String _localImportCacheStatus = uncheckedStatus;
  LocalModelImportCacheSummary? _localImportCacheSummary;
  String _sttAudioImportCacheStatus = uncheckedStatus;
  SttAudioImportCacheSummary? _sttAudioImportCacheSummary;
  String _visionImageImportCacheStatus = uncheckedStatus;
  VisionImageImportCacheSummary? _visionImageImportCacheSummary;
  String _ttsPlaybackAudioCacheStatus = uncheckedStatus;
  TtsPlaybackAudioCacheSummary? _ttsPlaybackAudioCacheSummary;
  String _tokenizerImportStatus = idleStatus;
  double? _downloadProgress;
  bool _loadingRuntime = true;
  bool _pickingModel = false;
  bool _pickingModelDirectory = false;
  bool _pickingEdgeModelDirectory = false;
  bool _pickingDownloadDirectory = false;
  bool _pickingTokenizer = false;
  bool _pickingSttAudio = false;
  bool _pickingVisionImage = false;
  bool _cleaningSttAudioImports = false;
  bool _cleaningVisionImageImports = false;
  bool _cleaningTtsAudioOutputs = false;
  bool _importingLocalModel = false;
  bool _downloading = false;
  bool _smokingNativeRuntime = false;
  bool _probingModel = false;
  bool _warmingModel = false;
  bool _syncingEdgeModelDirectory = false;
  String _edgeModelDirectoryScanStatus = aqliEdgeDirectoryScanStatus(
    configuredPath: configuredAqliEdgeDirectoryPath(),
  );
  String? _edgeModelDirectoryScanDetails;
  DateTime? _edgeModelDirectoryScannedAt;
  final List<ChatMessage> _messages = [];
  final List<LogEntry> _logs = [];
  NativeRunDiagnostics? _lastRunDiagnostics;
  String? _lastTtsPlaybackAudioPath;
  final DebouncedAsyncRequestLifecycle _remoteCacheStatusLifecycle =
      DebouncedAsyncRequestLifecycle();
  final AsyncRequestLifecycle _localImportCacheStatusLifecycle =
      AsyncRequestLifecycle();
  final AsyncRequestLifecycle _sttAudioImportCacheStatusLifecycle =
      AsyncRequestLifecycle();
  final AsyncRequestLifecycle _visionImageImportCacheStatusLifecycle =
      AsyncRequestLifecycle();
  final AsyncRequestLifecycle _ttsPlaybackAudioCacheStatusLifecycle =
      AsyncRequestLifecycle();
  final ModelPreparationRequestLifecycle _modelPreparationLifecycle =
      ModelPreparationRequestLifecycle();
  final RunRequestLifecycle _runLifecycle = RunRequestLifecycle();
  final Set<String> _tokenizerPromptedModelPaths = {};
  final Set<String> _automaticTokenizerRecoveryAttemptedModelPaths = {};
  final Map<String, LocalModelImportMetadata> _localModelImportMetadataByPath =
      {};

  String get _hfModelId {
    return effectiveHuggingFaceRepository(
      input: _hfRepositoryController.text,
      fallback: defaultHuggingFaceModelId,
    );
  }

  String get _hfToken => _hfTokenController.text.trim();

  String get _kaggleHandle {
    return effectiveKaggleModelHandle(
      input: _kaggleHandleController.text,
      fallback: defaultKaggleModelHandle,
    );
  }

  String get _kaggleFilePath => _kaggleFilePathController.text.trim();

  String get _kaggleCredentials => _kaggleCredentialsController.text.trim();

  String get _currentNativeMode => nativeModeForRunMode(_runMode);

  bool get _running => _runLifecycle.running;

  bool get _edgeModelDirectoryConfigured {
    return _effectiveEdgeModelDirectoryPath != null;
  }

  bool get _edgeModelDirectoryResetAvailable {
    return _selectedEdgeModelDirectoryPath != null;
  }

  String? get _effectiveEdgeModelDirectoryPath {
    return effectiveAqliEdgeDirectoryPath(
      selectedPath: _selectedEdgeModelDirectoryPath,
      configuredPath: configuredAqliEdgeDirectoryPath(),
    );
  }

  String? get _edgeModelDirectoryTooltip {
    final path = _effectiveEdgeModelDirectoryPath;
    if (path == null) {
      return 'Choose edge directory or set AQLI_EDGE_DIR to scan edge models';
    }
    if (_syncingEdgeModelDirectory) {
      return 'Edge directory sync is running';
    }
    return 'Sync saved models from $path';
  }

  String get _edgeModelDirectoryStatus {
    return aqliEdgeDirectoryStatus(
      configuredPath: configuredAqliEdgeDirectoryPath(),
      selectedPath: _selectedEdgeModelDirectoryPath,
      syncing: _syncingEdgeModelDirectory,
    );
  }

  String get _currentRunPrompt {
    return runPromptForRunMode(
      runMode: _runMode,
      prompt: _promptController.text,
      sttAudioPath: _sttAudioPathController.text,
      visionImagePath: _visionImagePathController.text,
    );
  }

  String? get _currentRunInputPath {
    return runInputPathForRunMode(
      runMode: _runMode,
      sttAudioPath: _sttAudioPathController.text,
      visionImagePath: _visionImagePathController.text,
    );
  }

  String get _currentRunChatText {
    return userChatTextForRunMode(
      runMode: _runMode,
      prompt: _promptController.text,
      sttAudioPath: _sttAudioPathController.text,
      visionImagePath: _visionImagePathController.text,
    );
  }

  RunRequestSnapshot _currentRunRequestSnapshot({
    TtsOutputMode? ttsOutputMode,
    int? maxGeneratedTokens,
  }) {
    return RunRequestSnapshot(
      runMode: _runMode,
      selectedFormat: _selectedFormat,
      ttsOutputMode: ttsOutputMode ?? _ttsOutputMode,
      voice: _voiceController.text,
      maxGeneratedTokens: maxGeneratedTokens ?? _maxGeneratedTokens,
    );
  }

  String? get _modelLifecycleBusyReason {
    return modelLifecycleBusyReason(
      importingLocalModel: _importingLocalModel,
      probingModel: _probingModel,
      warmingModel: _warmingModel,
    );
  }

  String? get _remoteDownloadBusyReason {
    return remoteDownloadBusyReason(
      downloading: _downloading,
      pickingDownloadDirectory: _pickingDownloadDirectory,
    );
  }

  bool _logIfModelLifecycleBusy(String action) {
    final reason = _modelLifecycleBusyReason;
    if (reason == null) {
      return false;
    }
    _log(ignoredActionLogLine(action: action, reason: reason));
    return true;
  }

  bool _logIfRemoteDownloadBusy(String action) {
    final reason = _remoteDownloadBusyReason;
    if (reason == null) {
      return false;
    }
    _log(ignoredActionLogLine(action: action, reason: reason));
    return true;
  }

  String get _currentRemoteSourceId {
    return _remoteIdentityFor(_modelSource)?.sourceId ?? '';
  }

  RemoteModelSourceIdentity? _remoteIdentityFor(ModelSource source) {
    return remoteModelSourceIdentity(
      source: source,
      huggingFaceModelId: _hfModelId,
      kaggleHandle: _kaggleHandle,
    );
  }

  @override
  void initState() {
    super.initState();
    _promptController.addListener(_handlePromptChanged);
    _voiceController.addListener(_handleVoiceChanged);
    _sttAudioPathController.addListener(_handleSttAudioPathChanged);
    _visionImagePathController.addListener(_handleVisionImagePathChanged);
    _log('Example started');
    unawaited(_loadLocalModelImportRootPath());
    unawaited(_loadSttAudioImportRootPath());
    unawaited(_loadVisionImageImportRootPath());
    unawaited(_loadEdgeModelDirectoryPreferenceAndModelLibrary());
    unawaited(_refreshTtsPlaybackAudioCacheStatus());
    unawaited(_loadRuntime());
  }

  @override
  void dispose() {
    _remoteCacheStatusLifecycle.dispose();
    unawaited(_aqli.releaseModelCacheOnNativeEdge().catchError((_) {}));
    _hfClient.close();
    _kaggleClient.close();
    _audioPlayer.dispose();
    _chatScrollController.dispose();
    _hfRepositoryController.dispose();
    _kaggleHandleController.dispose();
    _kaggleFilePathController.dispose();
    _kaggleCredentialsController.dispose();
    _modelPathController.dispose();
    _downloadDirectoryController.dispose();
    _hfTokenController.dispose();
    _promptController.removeListener(_handlePromptChanged);
    _promptController.dispose();
    _voiceController.removeListener(_handleVoiceChanged);
    _voiceController.dispose();
    _sttAudioPathController.removeListener(_handleSttAudioPathChanged);
    _sttAudioPathController.dispose();
    _visionImagePathController.removeListener(_handleVisionImagePathChanged);
    _visionImagePathController.dispose();
    super.dispose();
  }

  void _handlePromptChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  void _handleVoiceChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  void _handleSttAudioPathChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    unawaited(_refreshSttAudioImportCacheStatus());
  }

  void _handleVisionImagePathChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    unawaited(_refreshVisionImageImportCacheStatus());
  }

  Future<void> _loadRuntime({bool restoreDownloadedModel = true}) async {
    if (mounted) {
      setState(() {
        _loadingRuntime = true;
      });
    }
    _log(
      restoreDownloadedModel
          ? 'Loading Aqli Edge runtime'
          : 'Refreshing Aqli Edge runtime health',
    );
    try {
      final platformVersion = await _aqli.getPlatformVersion();
      final profile = await _aqli.getRuntimeProfile();
      final health = await _aqli.getNativeRuntimeHealth();
      final nativeInfo = health.info;
      final delegates = health.delegates;
      if (!mounted) return;
      setState(() {
        _platformVersion = platformVersion ?? unknownPlatformVersionStatus;
        _profile = profile;
        _nativeInfo = nativeInfo;
        _nativeHealth = health;
        _delegates = delegates;
        _loadingRuntime = false;
      });
      for (final line in runtimeStartupLogLines(nativeInfo, delegates)) {
        _log(line);
      }
      _log('Runtime health: ${health.summary}');
      _log('Runtime health next: ${health.nextStep}');
      _logSelectedNativeReadiness();
      if (restoreDownloadedModel) {
        final restored = await _restoreDownloadedModel();
        if (!restored) {
          await _refreshRemoteCacheStatus();
        }
      }
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _nativeHealth = null;
        _loadingRuntime = false;
      });
      _log('Runtime load failed: ${error.message ?? error.code}');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _nativeHealth = null;
        _loadingRuntime = false;
      });
      _log('Runtime load failed: $error');
    }
  }

  Future<void> _refreshNativeRuntimeState({required String reason}) async {
    final previousCacheStatus = _directFfiCacheStatus();
    try {
      final health = await _aqli.getNativeRuntimeHealth();
      if (!mounted) {
        return;
      }
      final nextCacheStatus = directFfiModelCacheLabel(health.info);
      setState(() {
        _nativeInfo = health.info;
        _nativeHealth = health;
        _delegates = health.delegates;
      });
      if (previousCacheStatus != nextCacheStatus) {
        _log('Direct FFI cache updated after $reason: $nextCacheStatus');
      }
    } catch (error) {
      _log(
        'Native runtime state refresh skipped after $reason: '
        '${requestErrorMessage(error)}',
      );
    }
  }

  String? _nativeSmokePreflightBlockReason() {
    return _currentNativeSmokePreflightState().blockReason;
  }

  NativeSmokePreflightState _currentNativeSmokePreflightState() {
    return nativeSmokePreflightState(
      runMode: _runMode,
      typedModelPath: _modelPathController.text,
      selectedModelPath: _modelPath,
      sttAudioPath: _sttAudioPathController.text,
      sttAudioImportRootPath: _sttAudioImportRootPath,
      visionImagePath: _visionImagePathController.text,
      visionImageImportRootPath: _visionImageImportRootPath,
      running: _running,
      downloading: _downloading,
      importingLocalModel: _importingLocalModel,
      pickingModel: _pickingModel,
      pickingModelDirectory: _pickingModelDirectory,
      pickingDownloadDirectory: _pickingDownloadDirectory,
      pickingTokenizer: _pickingTokenizer,
      pickingSttAudio: _pickingSttAudio,
      pickingVisionImage: _pickingVisionImage,
      loadingRuntime: _loadingRuntime,
    );
  }

  Future<void> _runNativeSmokeTest() async {
    if (_smokingNativeRuntime) {
      _log('Native smoke test is already running');
      return;
    }
    final blockReason = _nativeSmokePreflightBlockReason();
    if (blockReason != null) {
      final message = 'Native smoke test blocked: $blockReason';
      if (mounted) {
        setState(() {
          _lastNativeSmokeTest = null;
          _nativeSmokeError = blockReason;
        });
      }
      _log(message);
      _showStatusSnackBar(message);
      return;
    }

    if (mounted) {
      setState(() {
        _smokingNativeRuntime = true;
        _nativeSmokeError = null;
      });
    }
    _log('Native smoke test started');

    try {
      final target = nativeModelPathActionTarget(
        typedPath: _modelPathController.text,
        selectedModelPath: _modelPath,
      );
      var modelPath = target.requestedPath;
      if (target.usesDefaultMemoryModel) {
        _log('Native smoke target uses memory bridge model');
      } else if (!target.requestsMemoryModel) {
        final nativeModel = await _resolveAndPromoteNativeModelPath(
          modelPath,
          reason: 'native smoke test',
        );
        modelPath = nativeModel.importedPath;
      }

      final request = await _nativeSmokeOperationRequest(modelPath);
      if (request == null) {
        if (mounted) {
          setState(() {
            _lastNativeSmokeTest = null;
            _nativeSmokeError = 'Native smoke request was cancelled';
          });
        }
        return;
      }
      final smoke = await _aqli.smokeNativeEdge(request: request);
      if (mounted) {
        setState(() {
          _nativeInfo = smoke.health.info;
          _nativeHealth = smoke.health;
          _delegates = smoke.health.delegates;
          _lastNativeSmokeTest = smoke;
          _nativeSmokeError = null;
        });
      }
      for (final line in nativeSmokeLogLines(smoke)) {
        _log(line);
      }
      _showStatusSnackBar(nativeSmokeStatusMessage(smoke));
    } catch (error) {
      final message = requestErrorMessage(error);
      if (mounted) {
        setState(() {
          _lastNativeSmokeTest = null;
          _nativeSmokeError = message;
        });
      }
      _log('Native smoke test failed: $message');
      _showStatusSnackBar(nativeSmokeNeedsAttentionMessage);
    } finally {
      if (mounted) {
        setState(() {
          _smokingNativeRuntime = false;
        });
      }
    }
  }

  Future<AqliEdgeOperationRequest?> _nativeSmokeOperationRequest(
    String modelPath,
  ) async {
    final smokeSnapshot = _currentRunRequestSnapshot(
      ttsOutputMode: TtsOutputMode.play,
      maxGeneratedTokens: 1,
    );
    final operationPreparation = await prepareNativeOperationPlan(
      snapshot: smokeSnapshot,
      modelPath: modelPath,
      resolvePrompt: () {
        final prompt = _currentRunPrompt;
        return prompt.trim().isEmpty ? 'aqli edge smoke' : prompt;
      },
      initialInputPath: _currentRunInputPath,
      resolveTtsOutputPath: (outputMode) async {
        final outputPath = await resolveTtsOutputPath(
          outputMode: outputMode,
          onLog: _log,
        );
        if (outputPath != null) {
          _log('Native smoke TTS output path: $outputPath');
        }
        return outputPath;
      },
      prepareSttInputPath: _prepareSttAudioForRun,
      prepareVisionInputPath: _prepareVisionImageForRun,
      ttsCancelledLogLine: 'Native smoke test blocked: no TTS output path',
      sttCancelledLogLine:
          'Native smoke test blocked: choose an STT audio file',
      visionCancelledLogLine:
          'Native smoke test blocked: choose a Vision image file',
    );
    if (!operationPreparation.ready) {
      final logLine = operationPreparation.logLine;
      if (logLine != null && logLine.isNotEmpty) {
        _log(logLine);
      }
      return null;
    }
    return operationPreparation.operation?.request;
  }

  Future<void> _loadModelLibrary() async {
    try {
      final root = await _modelLibraryRootDirectory();
      var library = await readModelLibrary(root);
      final hydration = await hydrateLocalModelLibraryImportMetadata(
        rootDir: root,
        library: library,
        loadImportMetadata: _modelLibraryImportMetadataForEntry,
      );
      library = hydration.library;
      final edgeDirectorySync = await _syncConfiguredAqliEdgeDirectory(
        root: root,
        library: library,
      );
      final edgeDirectoryScannedAt = edgeDirectorySync == null
          ? null
          : DateTime.now().toUtc();
      if (edgeDirectorySync != null) {
        library = edgeDirectorySync.library;
      }
      final startupEdgeSelection = aqliEdgeDirectoryStartupSelection(
        library: library,
        hasCurrentModel:
            normalizedModelPath(_modelPath) != null ||
            normalizedModelPath(_modelPathController.text) != null,
        preferredFormat: _selectedFormat,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(library);
        _modelLibraryEntries = library.entries;
        _edgeModelDirectoryScanStatus = edgeDirectorySync == null
            ? aqliEdgeDirectoryScanStatus(
                configuredPath: configuredAqliEdgeDirectoryPath(),
              )
            : aqliEdgeDirectoryLibrarySyncStatus(
                edgeDirectorySync,
                selectedEntry: startupEdgeSelection,
              );
        _edgeModelDirectoryScanDetails = edgeDirectorySync == null
            ? null
            : aqliEdgeDirectoryScanDetails(edgeDirectorySync.scan);
        _edgeModelDirectoryScannedAt = edgeDirectoryScannedAt;
      });
      if (startupEdgeSelection != null) {
        _selectSavedModel(
          startupEdgeSelection,
          feedback: false,
          logLine: aqliEdgeDirectoryStartupSelectedLogLine(
            startupEdgeSelection,
          ),
        );
      }
      if (hydration.hydratedAny) {
        _log(modelLibraryHydratedLogLine(hydration));
      }
      final edgeDirectoryMerge = edgeDirectorySync?.merge;
      if (edgeDirectoryMerge != null && edgeDirectoryMerge.changed) {
        _log(aqliEdgeDirectoryScanMergedLogLine(edgeDirectoryMerge));
      }
      _log(modelLibraryLoadedLogLine(library));
      unawaited(_refreshLocalModelImportCacheStatus());
    } catch (error) {
      if (mounted) {
        setState(() {
          _modelLibraryStatus = modelLibraryUnavailableStatus;
        });
      }
      _log('Model library load failed: $error');
    }
  }

  Future<void> _loadEdgeModelDirectoryPreferenceAndModelLibrary() async {
    await _loadEdgeModelDirectoryPreference();
    await _loadModelLibrary();
  }

  Future<void> _loadEdgeModelDirectoryPreference() async {
    try {
      final root = await _modelLibraryRootDirectory();
      final preferences = await readAqliEdgeDirectoryPreferences(root);
      final selectedPath = preferences.selectedPath;
      if (selectedPath == null || _selectedEdgeModelDirectoryPath != null) {
        return;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedEdgeModelDirectoryPath = selectedPath;
        _edgeModelDirectoryScanStatus = aqliEdgeDirectoryScanStatus(
          configuredPath: selectedPath,
        );
        _edgeModelDirectoryScanDetails = null;
        _edgeModelDirectoryScannedAt = null;
      });
      _log('Restored edge model directory: $selectedPath');
    } catch (error) {
      _log('Edge model directory preference load skipped: $error');
    }
  }

  Future<AqliEdgeDirectoryLibrarySyncResult?> _syncConfiguredAqliEdgeDirectory({
    required Directory root,
    required ModelLibrary library,
  }) async {
    final result = await syncConfiguredAqliEdgeDirectoryModelLibrary(
      rootDir: root,
      library: library,
      selectedPath: _selectedEdgeModelDirectoryPath,
    );
    if (result != null) {
      _log(aqliEdgeDirectoryScanLogLine(result.scan));
    }
    return result;
  }

  Future<void> _syncEdgeModelDirectoryFromAction() async {
    if (_syncingEdgeModelDirectory) {
      return;
    }
    final configuredPath = _effectiveEdgeModelDirectoryPath;
    if (configuredPath == null) {
      const message =
          'Choose edge directory or set AQLI_EDGE_DIR to scan edge models';
      _log(message);
      _showStatusSnackBar(message);
      return;
    }

    setState(() {
      _syncingEdgeModelDirectory = true;
      _edgeModelDirectoryScanStatus = aqliEdgeDirectoryScanStatus(
        configuredPath: configuredPath,
        scanning: true,
      );
      _edgeModelDirectoryScanDetails = null;
      _edgeModelDirectoryScannedAt = null;
    });
    try {
      final root = await _modelLibraryRootDirectory();
      final library = await readModelLibrary(root);
      final result = await _syncConfiguredAqliEdgeDirectory(
        root: root,
        library: library,
      );
      if (!mounted) {
        return;
      }
      final updatedLibrary = result?.library ?? library;
      final scannedAt = result == null ? null : DateTime.now().toUtc();
      final syncSelection = result == null
          ? null
          : aqliEdgeDirectoryAutoSelection(
              library: updatedLibrary,
              hasCurrentModel:
                  normalizedModelPath(_modelPath) != null ||
                  normalizedModelPath(_modelPathController.text) != null,
              preferredFormat: _selectedFormat,
            );
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(updatedLibrary);
        _modelLibraryEntries = updatedLibrary.entries;
        _edgeModelDirectoryScanStatus = result == null
            ? aqliEdgeDirectoryScanStatus(configuredPath: configuredPath)
            : aqliEdgeDirectoryLibrarySyncStatus(
                result,
                selectedEntry: syncSelection,
              );
        _edgeModelDirectoryScanDetails = result == null
            ? null
            : aqliEdgeDirectoryScanDetails(result.scan);
        _edgeModelDirectoryScannedAt = scannedAt;
      });
      if (syncSelection != null) {
        _selectSavedModel(
          syncSelection,
          feedback: false,
          logLine: aqliEdgeDirectoryFormatSelectedLogLine(syncSelection),
        );
      }
      final merge = result?.merge;
      final selectionMessage = syncSelection == null
          ? null
          : aqliEdgeDirectoryFormatSelectedLogLine(syncSelection);
      final message = result == null || merge == null
          ? 'AQLI_EDGE_DIR sync found no mobile models'
          : aqliEdgeDirectoryScanMergedLogLine(merge);
      _log(message);
      _showStatusSnackBar(selectionMessage ?? message);
    } catch (error) {
      final message = 'AQLI_EDGE_DIR sync failed: $error';
      _log(message);
      _showStatusSnackBar('AQLI_EDGE_DIR sync failed');
    } finally {
      if (mounted) {
        setState(() {
          _syncingEdgeModelDirectory = false;
        });
      }
    }
  }

  Future<void> _chooseEdgeModelDirectory() async {
    if (_pickingEdgeModelDirectory) {
      _log('Edge model directory picker is already open');
      return;
    }
    setState(() {
      _pickingEdgeModelDirectory = true;
    });
    _log('Opening edge model directory picker');
    try {
      final selected = await getDirectoryPath(
        confirmButtonText: 'Use edge model directory',
      );
      final normalized = normalizedAqliEdgeDirectoryPath(selected);
      if (normalized == null) {
        _log('Edge model directory picker cancelled');
        return;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedEdgeModelDirectoryPath = normalized;
        _edgeModelDirectoryScanStatus = aqliEdgeDirectoryScanStatus(
          configuredPath: normalized,
        );
        _edgeModelDirectoryScanDetails = null;
        _edgeModelDirectoryScannedAt = null;
      });
      _log('Selected edge model directory: $normalized');
      await _rememberEdgeModelDirectorySelection(normalized);
      await _syncEdgeModelDirectoryFromAction();
    } catch (error) {
      _log('Edge model directory picker failed: $error');
      _showStatusSnackBar('Edge model directory picker failed');
    } finally {
      if (mounted) {
        setState(() {
          _pickingEdgeModelDirectory = false;
        });
      }
    }
  }

  Future<void> _resetEdgeModelDirectorySelection() async {
    if (_selectedEdgeModelDirectoryPath == null) {
      const message = 'No selected edge directory override';
      _log(message);
      _showStatusSnackBar(message);
      return;
    }
    final fallbackPath = configuredAqliEdgeDirectoryPath();
    if (!mounted) {
      return;
    }
    setState(() {
      _selectedEdgeModelDirectoryPath = null;
      _edgeModelDirectoryScanStatus = aqliEdgeDirectoryScanStatus(
        configuredPath: fallbackPath,
      );
      _edgeModelDirectoryScanDetails = null;
      _edgeModelDirectoryScannedAt = null;
    });
    await _clearEdgeModelDirectorySelection();
    final message = fallbackPath == null
        ? 'Edge model directory reset: no AQLI_EDGE_DIR configured'
        : 'Edge model directory reset to AQLI_EDGE_DIR: $fallbackPath';
    _log(message);
    _showStatusSnackBar(message);
    if (fallbackPath != null) {
      await _syncEdgeModelDirectoryFromAction();
    }
  }

  Future<void> _rememberEdgeModelDirectorySelection(String path) async {
    try {
      final root = await _modelLibraryRootDirectory();
      final file = await writeAqliEdgeDirectoryPreferences(
        rootDir: root,
        preferences: AqliEdgeDirectoryPreferences.selection(selectedPath: path),
      );
      _log('Edge model directory preference saved: ${file.path}');
    } catch (error) {
      _log('Edge model directory preference save skipped: $error');
    }
  }

  Future<void> _clearEdgeModelDirectorySelection() async {
    try {
      final root = await _modelLibraryRootDirectory();
      final file = await writeAqliEdgeDirectoryPreferences(
        rootDir: root,
        preferences: AqliEdgeDirectoryPreferences.empty(),
      );
      _log('Edge model directory preference cleared: ${file.path}');
    } catch (error) {
      _log('Edge model directory preference clear skipped: $error');
    }
  }

  Future<ModelLibraryEntryImportMetadata?> _modelLibraryImportMetadataForEntry(
    ModelLibraryEntry entry,
  ) async {
    final metadata = await readLocalModelImportManifest(File(entry.modelPath));
    if (metadata == null) {
      return null;
    }
    _localModelImportMetadataByPath[p.normalize(entry.modelPath)] = metadata;
    return ModelLibraryEntryImportMetadata(
      originalPath: metadata.originalPath,
      modelBytes: metadata.bytes,
    );
  }

  Future<bool> _restoreDownloadedModel() async {
    final source = _modelSource;
    if (!source.isRemote) {
      return false;
    }
    try {
      final identity = _remoteIdentityFor(source);
      if (identity == null) {
        return false;
      }
      final format = _selectedFormat;
      final dir = await _remoteTargetDirectoryForSource(source);
      final restored = await restoreRemoteModelCache(
        rootDir: dir,
        provider: identity.provider,
        sourceId: identity.sourceId,
        format: format,
      );
      if (restored == null) {
        return false;
      }
      final presentation = remoteModelCacheRestorePresentation(restored);
      if (!mounted ||
          source != _modelSource ||
          identity.sourceId != _currentRemoteSourceId ||
          format != _selectedFormat) {
        return false;
      }
      _setModelPath(presentation.modelFile.path, source: source);
      if (!mounted) return true;
      setState(() {
        _downloadStatus = readyStatus;
        _remoteCacheStatus = presentation.status;
      });
      for (final line in presentation.logLines) {
        _log(line);
      }
      return true;
    } catch (error) {
      _log('Downloaded model restore skipped: $error');
      return false;
    }
  }

  Future<void> _restoreDownloadedModelAfterFormatChange() async {
    final restored = await _restoreDownloadedModel();
    if (!restored) {
      await _refreshRemoteCacheStatus();
      unawaited(_probeSelectedModel());
    }
  }

  Future<void> _restoreDownloadedModelAndRefreshCache() async {
    final restored = await _restoreDownloadedModel();
    if (!restored) {
      await _refreshRemoteCacheStatus();
    }
  }

  void _scheduleRemoteCacheStatusRefresh() {
    if (!mounted) {
      _remoteCacheStatusLifecycle.cancel();
      return;
    }
    _remoteCacheStatusLifecycle.schedule(const Duration(milliseconds: 250), (
      _,
    ) {
      if (!mounted) {
        return;
      }
      unawaited(_refreshRemoteCacheStatus());
    });
    setState(() {
      _remoteCacheStatus = remoteModelScheduledCacheStatus(_modelSource);
    });
  }

  Future<void> _refreshRemoteCacheStatus({bool scanFallback = false}) async {
    final request = _remoteCacheStatusLifecycle.beginImmediateRequest();
    final source = _modelSource;
    if (!source.isRemote) {
      if (!mounted) return;
      setState(() {
        _remoteCacheStatus = remoteModelLocalSourceStatus;
      });
      return;
    }

    final identity = _remoteIdentityFor(source);
    if (identity == null) {
      if (!mounted) return;
      setState(() {
        _remoteCacheStatus = remoteModelLocalSourceStatus;
      });
      return;
    }
    final format = _selectedFormat;
    if (mounted) {
      setState(() {
        _remoteCacheStatus = remoteModelCacheCheckingStatus;
      });
    }

    final dir = await _remoteTargetDirectoryForSource(source);
    final inspection = await inspectRemoteModelCache(
      rootDir: dir,
      provider: identity.provider,
      sourceId: identity.sourceId,
      format: format,
      scanFallback: scanFallback,
    );
    if (!mounted || !_remoteCacheStatusLifecycle.isCurrent(request)) {
      return;
    }
    setState(() {
      _remoteCacheStatus = inspection.summary;
    });
  }

  Future<void> _chooseLocalModel() async {
    if (_pickingModel) {
      _log('Local model picker is already open');
      return;
    }
    setState(() {
      _pickingModel = true;
    });
    _log('Opening local model picker');
    try {
      final file = await _openLocalModelFilePicker();
      if (file == null) {
        _log('Local model picker cancelled');
        return;
      }
      final model = await _resolveNativeModelPath(
        file.path,
        reason: 'file picker',
        sourceOverride: ModelSource.local,
      );
      final nativeModel = requireNativeModelPathState(model);
      _applyNativeModelPathSelection(
        nativeModel,
        logLines: localModelFileLogLines(nativeModel),
      );
    } catch (error) {
      _log('Local model picker failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _pickingModel = false;
        });
      }
    }
  }

  Future<void> _chooseLocalModelDirectory() async {
    if (_pickingModelDirectory) {
      _log('Local model folder picker is already open');
      return;
    }
    setState(() {
      _pickingModelDirectory = true;
    });
    _log('Opening local model folder picker');
    try {
      final selected = await getDirectoryPath(
        confirmButtonText: 'Use model folder',
      );
      if (selected == null || selected.trim().isEmpty) {
        _log('Local model folder picker cancelled');
        return;
      }
      final model = await _resolveNativeModelPath(
        selected,
        reason: 'folder picker',
        sourceOverride: ModelSource.local,
      );
      final nativeModel = requireNativeModelPathState(model);
      _applyNativeModelPathSelection(
        nativeModel,
        logLines: localModelFolderLogLines(nativeModel),
      );
    } catch (error) {
      _log('Local model folder picker failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _pickingModelDirectory = false;
        });
      }
    }
  }

  Future<void> _chooseSttAudioFile() async {
    if (_pickingSttAudio) {
      _log('STT audio picker is already open');
      return;
    }
    setState(() {
      _pickingSttAudio = true;
    });
    _log('Opening STT audio picker');
    try {
      final file = await openFile(acceptedTypeGroups: sttAudioFileTypeGroups);
      if (file == null) {
        _log('STT audio picker cancelled');
        return;
      }
      final imported = await _importSttAudioForNative(file.path);
      _sttAudioPathController.text = imported.path;
      for (final line in sttAudioSelectionLogLines(
        selectedPath: file.path,
        importedPath: imported.path,
      )) {
        _log(line);
      }
    } catch (error) {
      _log('STT audio picker failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _pickingSttAudio = false;
        });
      }
    }
  }

  void _clearSttAudioFile() {
    _sttAudioPathController.clear();
    _log('Cleared STT audio file');
  }

  Future<void> _cleanSttAudioImportCache() async {
    if (_cleaningSttAudioImports) {
      _log('STT audio cache cleanup is already running');
      return;
    }
    setState(() {
      _cleaningSttAudioImports = true;
    });
    _log('Cleaning STT audio import cache');
    try {
      final importRoot = await _sttAudioImportRootDirectory();
      final result = await pruneSttAudioImportCache(
        importRoot: importRoot,
        maxEntries: 1,
        preservePath: _activeSttAudioImportCachePreservePath(),
      );
      if (!mounted) {
        return;
      }
      final message = sttAudioImportCacheCleanupSummary(result);
      _log(message);
      _showStatusSnackBar(message);
      unawaited(_refreshSttAudioImportCacheStatus(importRoot: importRoot));
    } catch (error) {
      _log('STT audio cache cleanup skipped: $error');
      _showStatusSnackBar('STT audio cache cleanup skipped');
    } finally {
      if (mounted) {
        setState(() {
          _cleaningSttAudioImports = false;
        });
      } else {
        _cleaningSttAudioImports = false;
      }
    }
  }

  Future<void> _chooseVisionImageFile() async {
    if (_pickingVisionImage) {
      _log('Vision image picker is already open');
      return;
    }
    setState(() {
      _pickingVisionImage = true;
    });
    _log('Opening Vision image picker');
    try {
      final file = await openFile(
        acceptedTypeGroups: visionImageFileTypeGroups,
      );
      if (file == null) {
        _log('Vision image picker cancelled');
        return;
      }
      final imported = await _importVisionImageForNative(file.path);
      _visionImagePathController.text = imported.path;
      for (final line in visionImageSelectionLogLines(
        selectedPath: file.path,
        importedPath: imported.path,
      )) {
        _log(line);
      }
    } catch (error) {
      _log('Vision image picker failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _pickingVisionImage = false;
        });
      }
    }
  }

  void _clearVisionImageFile() {
    _visionImagePathController.clear();
    _log('Cleared Vision image file');
  }

  Future<void> _cleanVisionImageImportCache() async {
    if (_cleaningVisionImageImports) {
      _log('Vision image cache cleanup is already running');
      return;
    }
    setState(() {
      _cleaningVisionImageImports = true;
    });
    _log('Cleaning Vision image import cache');
    try {
      final importRoot = await _visionImageImportRootDirectory();
      final result = await pruneVisionImageImportCache(
        importRoot: importRoot,
        maxEntries: 1,
        preservePath: _activeVisionImageImportCachePreservePath(),
      );
      if (!mounted) {
        return;
      }
      final message = visionImageImportCacheCleanupSummary(result);
      _log(message);
      _showStatusSnackBar(message);
      unawaited(_refreshVisionImageImportCacheStatus(importRoot: importRoot));
    } catch (error) {
      _log('Vision image cache cleanup skipped: $error');
      _showStatusSnackBar('Vision image cache cleanup skipped');
    } finally {
      if (mounted) {
        setState(() {
          _cleaningVisionImageImports = false;
        });
      } else {
        _cleaningVisionImageImports = false;
      }
    }
  }

  Future<void> _cleanTtsPlaybackAudioCache() async {
    if (_cleaningTtsAudioOutputs) {
      _log('TTS playback cache cleanup is already running');
      return;
    }
    setState(() {
      _cleaningTtsAudioOutputs = true;
    });
    _log('Cleaning TTS playback audio cache');
    try {
      final tempDir = await getTemporaryDirectory();
      final result = await pruneTtsPlaybackAudioCache(
        directory: tempDir,
        maxEntries: 1,
        preservePath: _lastTtsPlaybackAudioPath,
      );
      if (!mounted) {
        return;
      }
      final message = ttsPlaybackAudioCleanupSummary(result);
      _log(message);
      _showStatusSnackBar(message);
      unawaited(_refreshTtsPlaybackAudioCacheStatus(directory: tempDir));
    } catch (error) {
      _log('TTS playback cache cleanup skipped: $error');
      _showStatusSnackBar('TTS playback cache cleanup skipped');
    } finally {
      if (mounted) {
        setState(() {
          _cleaningTtsAudioOutputs = false;
        });
      } else {
        _cleaningTtsAudioOutputs = false;
      }
    }
  }

  Future<void> _refreshTtsPlaybackAudioCacheStatus({
    Directory? directory,
  }) async {
    final request = _ttsPlaybackAudioCacheStatusLifecycle.beginRequest();
    try {
      final tempDir = directory ?? await getTemporaryDirectory();
      final summary = await inspectTtsPlaybackAudioCache(
        directory: tempDir,
        maxEntries: 1,
        preservePath: _lastTtsPlaybackAudioPath,
      );
      if (!mounted ||
          !_ttsPlaybackAudioCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _ttsPlaybackAudioCacheSummary = summary;
        _ttsPlaybackAudioCacheStatus = ttsPlaybackAudioCacheSummaryStatus(
          summary,
        );
      });
    } catch (error) {
      if (!mounted ||
          !_ttsPlaybackAudioCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _ttsPlaybackAudioCacheSummary = null;
        _ttsPlaybackAudioCacheStatus = 'Unavailable';
      });
      _log('TTS playback cache status unavailable: $error');
    }
  }

  bool get _canCleanTtsPlaybackAudioCache {
    return canCleanTtsPlaybackAudioCache(_ttsPlaybackAudioCacheSummary);
  }

  String get _ttsPlaybackAudioCleanupTooltip {
    return ttsPlaybackAudioCleanupTooltip(_ttsPlaybackAudioCacheSummary);
  }

  Future<void> _applyTypedModelPathNow() async {
    if (!hasPendingModelPathChange(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    )) {
      _log(modelPathAlreadyAppliedMessage);
      _showStatusSnackBar(modelPathAlreadyAppliedMessage);
      return;
    }
    final typed = _modelPathController.text.trim();
    if (typed.isEmpty) {
      _setModelPath(null, source: _modelSource);
      _log('Cleared typed model path');
      return;
    }
    try {
      final model = await _resolveNativeModelPath(
        typed,
        reason: 'typed model path',
        sourceOverride: sourceOverrideForPendingTypedModelPath(
          typedPath: typed,
          selectedModelPath: _modelPath,
          currentSource: _modelSource,
        ),
      );
      if (model == null) {
        return;
      }
      _applyNativeModelPathSelection(
        model,
        logLines: typedModelPathLogLines(model),
      );
    } catch (error) {
      _log('Typed model path is not ready: $error');
    }
  }

  Future<void> _importSelectedModelToSandbox() async {
    final action = sandboxModelImportAction(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
      currentSource: _modelSource,
      localImportRootPath: _localModelImportRootPath,
    );
    final blockMessage = action.blockMessage;
    if (blockMessage != null) {
      _log(blockMessage);
      _showStatusSnackBar(blockMessage);
      return;
    }
    try {
      final model = await _resolveNativeModelPath(
        action.modelPath!,
        reason: 'sandbox import',
        sourceOverride: action.sourceOverride,
      );
      if (model == null) {
        return;
      }
      final nativeModel = requireNativeModelPathState(model);
      _applyNativeModelPathSelection(
        nativeModel,
        logLines: sandboxImportLogLines(nativeModel),
        probe: false,
      );
      _showStatusSnackBar(sandboxImportResultMessage(nativeModel));
    } catch (error) {
      _log('Sandbox import failed: $error');
      _showStatusSnackBar(sandboxImportFailedMessage);
    }
  }

  Future<XFile?> _openLocalModelFilePicker({
    String? initialDirectory,
    String? confirmButtonText,
  }) {
    return openFile(
      initialDirectory: initialDirectory,
      confirmButtonText: confirmButtonText,
      acceptedTypeGroups: mobileModelFileTypeGroups,
    );
  }

  Future<Directory?> _chooseDownloadDirectory({required bool required}) async {
    if (_pickingDownloadDirectory) {
      _log(downloadDirectoryPickerAlreadyOpenLogLine);
      return _downloadDirectoryPath == null
          ? null
          : Directory(_downloadDirectoryPath!);
    }

    setState(() {
      _pickingDownloadDirectory = true;
    });
    _log(downloadDirectoryPickerOpeningLogLine);

    try {
      final fallback = await _defaultRemoteTargetDirectory();
      final selected = await getDirectoryPath(
        initialDirectory: _downloadDirectoryPath ?? fallback.parent.path,
        confirmButtonText: 'Use folder',
      );
      if (selected == null || selected.trim().isEmpty) {
        _log(downloadDirectoryPickerCancelledLogLine);
        return required
            ? null
            : await _remoteTargetDirectoryForSource(_modelSource);
      }

      final dir = Directory(selected);
      if (!mounted) return dir;
      _setDownloadDirectory(dir);
      _log(downloadDirectorySelectedLogLine(dir));
      unawaited(_refreshRemoteCacheStatus());
      return dir;
    } catch (error) {
      _log(downloadDirectoryPickerFailedLogLine(error));
      if (required) {
        return null;
      }
      return _remoteTargetDirectoryForSource(_modelSource);
    } finally {
      if (mounted) {
        setState(() {
          _pickingDownloadDirectory = false;
        });
      }
    }
  }

  Future<Directory?> _resolveDownloadDirectoryForDownload() async {
    if (_pickingDownloadDirectory) {
      _log(downloadDirectoryPickerWaitLogLine);
      return null;
    }

    final existing = existingDownloadDirectoryResolution(
      typedPath: _downloadDirectoryController.text,
      selectedPath: _downloadDirectoryPath,
    );
    final existingDir = existing.directory;
    if (existingDir != null) {
      final dir = existingDir;
      if (existing.fromStoredSelection) {
        return dir;
      }
      _setDownloadDirectory(dir);
      return dir;
    }

    final choice = await _askDownloadDirectoryChoice();
    if (choice == null || choice == DownloadDirectoryChoice.cancel) {
      return null;
    }

    if (choice == DownloadDirectoryChoice.useDefault) {
      final dir = await _defaultRemoteTargetDirectory();
      _setDownloadDirectory(dir, status: defaultDownloadDirectoryStatus);
      _log(defaultDownloadDirectoryLogLine(dir));
      return dir;
    }

    return _chooseDownloadDirectory(required: true);
  }

  Future<File> _importSttAudioForNative(String path) async {
    final importRoot = await _sttAudioImportRootDirectory();
    final result = await prepareSttAudioFileForNative(
      path: path,
      importRoot: importRoot,
      onLog: _log,
    );
    unawaited(
      _refreshSttAudioImportCacheStatus(
        importRoot: importRoot,
        preservePath: result.file.path,
      ),
    );
    return result.file;
  }

  Future<File> _importVisionImageForNative(String path) async {
    final importRoot = await _visionImageImportRootDirectory();
    final result = await prepareVisionImageFileForNative(
      path: path,
      importRoot: importRoot,
      onLog: _log,
    );
    unawaited(
      _refreshVisionImageImportCacheStatus(
        importRoot: importRoot,
        preservePath: result.file.path,
      ),
    );
    return result.file;
  }

  Future<Directory> _sttAudioImportRootDirectory() async {
    final support = await getApplicationSupportDirectory();
    final dir = sttAudioImportRootDirectory(support);
    if (_sttAudioImportRootPath != dir.path) {
      if (mounted) {
        setState(() {
          _sttAudioImportRootPath = dir.path;
        });
      } else {
        _sttAudioImportRootPath = dir.path;
      }
    }
    return dir;
  }

  Future<Directory> _visionImageImportRootDirectory() async {
    final support = await getApplicationSupportDirectory();
    final dir = visionImageImportRootDirectory(support);
    if (_visionImageImportRootPath != dir.path) {
      if (mounted) {
        setState(() {
          _visionImageImportRootPath = dir.path;
        });
      } else {
        _visionImageImportRootPath = dir.path;
      }
    }
    return dir;
  }

  Future<void> _loadSttAudioImportRootPath() async {
    try {
      final importRoot = await _sttAudioImportRootDirectory();
      await initializeSttAudioImportCache(importRoot: importRoot, onLog: _log);
      await _refreshSttAudioImportCacheStatus(importRoot: importRoot);
    } catch (error) {
      _log(sttAudioImportRootUnavailableLogLine(error));
    }
  }

  Future<void> _loadVisionImageImportRootPath() async {
    try {
      final importRoot = await _visionImageImportRootDirectory();
      await initializeVisionImageImportCache(
        importRoot: importRoot,
        onLog: _log,
      );
      await _refreshVisionImageImportCacheStatus(importRoot: importRoot);
    } catch (error) {
      _log(visionImageImportRootUnavailableLogLine(error));
    }
  }

  Future<void> _refreshSttAudioImportCacheStatus({
    Directory? importRoot,
    String? preservePath,
  }) async {
    final request = _sttAudioImportCacheStatusLifecycle.beginRequest();
    try {
      final root = importRoot ?? await _sttAudioImportRootDirectory();
      final activePath =
          preservePath ?? _activeSttAudioImportCachePreservePath();
      final summary = await inspectSttAudioImportCache(
        importRoot: root,
        maxEntries: 1,
        preservePath: activePath,
      );
      if (!mounted || !_sttAudioImportCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _sttAudioImportCacheSummary = summary;
        _sttAudioImportCacheStatus = sttAudioImportCacheSummaryStatus(summary);
      });
    } catch (error) {
      if (!mounted || !_sttAudioImportCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _sttAudioImportCacheSummary = null;
        _sttAudioImportCacheStatus = 'Unavailable';
      });
      _log('STT audio import cache status unavailable: $error');
    }
  }

  Future<void> _refreshVisionImageImportCacheStatus({
    Directory? importRoot,
    String? preservePath,
  }) async {
    final request = _visionImageImportCacheStatusLifecycle.beginRequest();
    try {
      final root = importRoot ?? await _visionImageImportRootDirectory();
      final activePath =
          preservePath ?? _activeVisionImageImportCachePreservePath();
      final summary = await inspectVisionImageImportCache(
        importRoot: root,
        maxEntries: 1,
        preservePath: activePath,
      );
      if (!mounted ||
          !_visionImageImportCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _visionImageImportCacheSummary = summary;
        _visionImageImportCacheStatus = visionImageImportCacheSummaryStatus(
          summary,
        );
      });
    } catch (error) {
      if (!mounted ||
          !_visionImageImportCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _visionImageImportCacheSummary = null;
        _visionImageImportCacheStatus = 'Unavailable';
      });
      _log('Vision image import cache status unavailable: $error');
    }
  }

  String? _activeSttAudioImportCachePreservePath() {
    return activeSttAudioImportCachePreservePath(_sttAudioPathController.text);
  }

  String? _activeVisionImageImportCachePreservePath() {
    return activeVisionImageImportCachePreservePath(
      _visionImagePathController.text,
    );
  }

  bool get _canCleanSttAudioImports {
    return canCleanSttAudioImports(_sttAudioImportCacheSummary);
  }

  bool get _canCleanVisionImageImports {
    return canCleanVisionImageImports(_visionImageImportCacheSummary);
  }

  String get _sttAudioImportCleanupTooltip {
    return sttAudioImportCleanupTooltip(_sttAudioImportCacheSummary);
  }

  String get _visionImageImportCleanupTooltip {
    return visionImageImportCleanupTooltip(_visionImageImportCacheSummary);
  }

  Future<DownloadDirectoryChoice?> _askDownloadDirectoryChoice() async {
    if (!mounted) return null;
    final defaultDir = await _defaultRemoteTargetDirectory();
    if (!mounted) return null;
    return showDownloadDirectoryChoiceDialog(
      context: context,
      defaultDirectoryPath: defaultDir.path,
    );
  }

  Future<void> _downloadHuggingFaceModel() async {
    final repository = _hfModelId;
    final format = _selectedFormat;

    await _downloadRemoteModel<HuggingFaceMobileModelDownloadResult>(
      source: ModelSource.huggingFace,
      start: huggingFaceMobileModelDownloadStart(repository),
      download: (targetDir) {
        return downloadHuggingFaceMobileModel(
          client: _hfClient,
          repository: repository,
          token: _hfToken,
          targetDir: targetDir,
          format: format,
          onProgress: _handleRemoteDownloadProgress,
          onLog: _log,
        );
      },
      complete: huggingFaceMobileModelDownloadCompletion,
      fail: (error) {
        return huggingFaceMobileModelDownloadFailure(
          error,
          modelId: repository,
        );
      },
    );
  }

  Future<void> _downloadKaggleModel() async {
    final handle = _kaggleHandle;
    final filePath = _kaggleFilePath;
    final format = _selectedFormat;

    await _downloadRemoteModel<KaggleMobileModelDownloadResult>(
      source: ModelSource.kaggle,
      start: kaggleMobileModelDownloadStart(handle),
      download: (targetDir) {
        return downloadKaggleMobileModel(
          client: _kaggleClient,
          handle: handle,
          filePath: filePath,
          credentials: _kaggleCredentials,
          targetDir: targetDir,
          format: format,
          onProgress: _handleRemoteDownloadProgress,
          onLog: _log,
        );
      },
      complete: kaggleMobileModelDownloadCompletion,
      fail: (error) {
        return kaggleMobileModelDownloadFailure(error, handle: handle);
      },
    );
  }

  Future<void> _downloadRemoteModel<T>({
    required ModelSource source,
    required RemoteModelDownloadStartPresentation start,
    required Future<T> Function(Directory targetDir) download,
    required RemoteModelDownloadCompletionPresentation Function(T result)
    complete,
    required RemoteModelDownloadFailurePresentation Function(Object error) fail,
  }) async {
    if (_logIfRemoteDownloadBusy('Download model')) {
      return;
    }
    final targetDir = await _resolveDownloadDirectoryForDownload();
    if (targetDir == null) {
      if (mounted) {
        setState(() {
          _downloadStatus = downloadDirectoryRequiredStatus;
        });
      }
      _log(downloadCancelledNoDirectoryLogLine);
      return;
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _downloadStatus = start.status;
    });
    _log(start.logLine);

    try {
      final result = await download(targetDir);
      final completion = complete(result);
      final primary = completion.primaryModel;
      if (primary != null) {
        _setModelPath(primary.path, source: source);
      }

      if (!mounted) return;
      setState(() {
        _downloadProgress = 1;
        _downloadStatus = completion.status;
      });
      _log(completion.logLine);
      unawaited(_refreshRemoteCacheStatus());
    } catch (error) {
      if (!mounted) return;
      final failure = fail(error);
      setState(() {
        _downloadStatus = failure.status;
      });
      _log(failure.logLine);
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
        });
      }
    }
  }

  void _handleRemoteDownloadProgress(RemoteModelDownloadProgress progress) {
    _setDownloadProgress(
      progress.completedFiles,
      progress.fileCount,
      progress.filename,
      skipped: progress.skipped,
    );
  }

  Future<Directory> _remoteTargetDirectoryForSource(ModelSource source) async {
    final base = await getApplicationSupportDirectory();
    return remoteModelTargetDirectory(
      applicationSupportDirectory: base,
      source: source,
      huggingFaceModelId: _hfModelId,
      kaggleHandle: _kaggleHandle,
      typedDownloadDirectory: _downloadDirectoryController.text,
      selectedDownloadDirectory: _downloadDirectoryPath,
    );
  }

  Future<Directory> _defaultRemoteTargetDirectory() async {
    final base = await getApplicationSupportDirectory();
    return defaultRemoteModelTargetDirectory(
      applicationSupportDirectory: base,
      source: _modelSource,
      huggingFaceModelId: _hfModelId,
      kaggleHandle: _kaggleHandle,
    );
  }

  Future<NativeModelPathState?> _resolveNativeModelPath(
    String path, {
    required String reason,
    ModelSource? sourceOverride,
  }) async {
    return resolveNativeModelPathForAction(
      path: path,
      reason: reason,
      currentSource: _modelSource,
      sourceOverride: sourceOverride,
      resolvePath: resolveMobileModelPath,
      importPath: _importModelPathWithAccessFallback,
    );
  }

  void _applyNativeModelPathSelection(
    NativeModelPathState state, {
    required Iterable<String> logLines,
    bool probe = true,
  }) {
    _setModelPath(state.importedPath, source: state.source, probe: probe);
    for (final line in logLines) {
      _log(line);
    }
  }

  Future<NativeModelPathState> _resolveAndPromoteNativeModelPath(
    String path, {
    required String reason,
    ModelSource? sourceOverride,
  }) async {
    final model = await _resolveNativeModelPath(
      path,
      reason: reason,
      sourceOverride: sourceOverride,
    );
    final nativeModel = requireNativeModelPathState(model);
    _promoteNativeModelPathSelection(nativeModel, reason: reason);
    return nativeModel;
  }

  Future<String> _ensureLocalModelImportedForNative(
    String resolved, {
    required ModelSource source,
    required String reason,
    bool updateSelection = true,
  }) async {
    if (isMemoryModelPath(resolved)) {
      return resolved;
    }
    if (!shouldImportResolvedModelForNative(
      source: source,
      resolvedPath: resolved,
    )) {
      return resolved;
    }

    final importRoot = await _localModelImportRootDirectory();
    final normalizedRoot = p.normalize(importRoot.path);
    final normalizedResolved = p.normalize(resolved);
    if (p.isWithin(normalizedRoot, normalizedResolved)) {
      if (mounted) {
        setState(() {
          _localImportStatus = 'Ready in app sandbox';
        });
      }
      return resolved;
    }

    final sourceFile = File(resolved);
    if (!await sourceFile.exists()) {
      return resolved;
    }

    final imported = await _importLocalModelFile(
      sourceFile,
      importRoot: importRoot,
      reason: reason,
    );
    if (updateSelection && imported.path != resolved) {
      _setModelPath(imported.path, source: ModelSource.local, probe: false);
    }
    return imported.path;
  }

  Future<String?> _importModelPathWithAccessFallback(
    String resolved, {
    required ModelSource source,
    required String reason,
  }) async {
    try {
      return await _ensureLocalModelImportedForNative(
        resolved,
        source: source,
        reason: reason,
        updateSelection: false,
      );
    } catch (error) {
      if (!shouldRequestReadAccessForModelPath(resolved, error)) {
        rethrow;
      }
      _log('Model path needs macOS file access before import: $resolved');
      return _requestLocalModelReadAccessAndImport(
        resolved,
        reason: '$reason permission grant',
      );
    }
  }

  Future<Directory> _localModelImportRootDirectory() async {
    final support = await getApplicationSupportDirectory();
    final dir = localModelImportRootDirectory(support);
    if (_localModelImportRootPath != dir.path) {
      if (mounted) {
        setState(() {
          _localModelImportRootPath = dir.path;
        });
      } else {
        _localModelImportRootPath = dir.path;
      }
    }
    return dir;
  }

  Future<void> _loadLocalModelImportRootPath() async {
    try {
      final importRoot = await _localModelImportRootDirectory();
      await _refreshLocalModelImportCacheStatus(importRoot: importRoot);
    } catch (error) {
      _log(localModelImportRootUnavailableLogLine(error));
    }
  }

  Future<void> _refreshLocalModelImportCacheStatus({
    Directory? importRoot,
  }) async {
    final request = _localImportCacheStatusLifecycle.beginRequest();
    try {
      final root = importRoot ?? await _localModelImportRootDirectory();
      final summary = await inspectLocalModelImportCache(
        importRoot: root,
        preservePaths: _preservedLocalModelImportPaths(),
      );
      if (!mounted || !_localImportCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _localImportCacheSummary = summary;
        _localImportCacheStatus = localModelImportCacheSummaryStatus(summary);
      });
    } catch (error) {
      if (!mounted || !_localImportCacheStatusLifecycle.isCurrent(request)) {
        return;
      }
      setState(() {
        _localImportCacheSummary = null;
        _localImportCacheStatus = 'Unavailable';
      });
      _log('Local model import cache status unavailable: $error');
    }
  }

  bool get _canCleanLocalModelImports {
    return canCleanLocalModelImports(_localImportCacheSummary);
  }

  String get _localModelImportCleanupTooltip {
    return localModelImportCleanupTooltip(_localImportCacheSummary);
  }

  Future<String?> _requestLocalModelReadAccessAndImport(
    String expectedPath, {
    required String reason,
  }) async {
    if (_pickingModel) {
      _log('Local model picker is already open');
      return null;
    }

    if (mounted) {
      setState(() {
        _pickingModel = true;
        _localImportStatus = 'Grant access to ${p.basename(expectedPath)}';
      });
    }
    _log('Select the model file again to grant macOS read access');

    try {
      final file = await _openLocalModelFilePicker(
        initialDirectory: p.dirname(expectedPath),
        confirmButtonText: 'Grant access',
      );
      if (file == null) {
        if (mounted) {
          setState(() {
            _localImportStatus = 'File access not granted';
          });
        }
        _log('Model import cancelled because file access was not granted');
        return null;
      }

      final selected = await resolveMobileModelPath(file.path);
      if (p.basename(selected) != p.basename(expectedPath)) {
        _log('Granted model differs from typed path: ${p.basename(selected)}');
      }
      final imported = await _importLocalModelFile(
        File(selected),
        importRoot: await _localModelImportRootDirectory(),
        reason: reason,
      );
      return imported.path;
    } finally {
      if (mounted) {
        setState(() {
          _pickingModel = false;
        });
      }
    }
  }

  Future<File> _importLocalModelFile(
    File source, {
    required Directory importRoot,
    required String reason,
  }) async {
    if (mounted) {
      setState(() {
        _importingLocalModel = true;
        _localImportStatus = 'Importing ${p.basename(source.path)}';
      });
    }
    _lastLocalModelSourcePath = source.path;
    _log('Importing local model for native runtime ($reason): ${source.path}');

    try {
      final result = await importLocalModelFileForNative(
        source: source,
        importRoot: importRoot,
        onLog: _log,
      );
      final imported = result.file;
      _localModelImportMetadataByPath[p.normalize(imported.path)] =
          result.metadata;
      unawaited(_refreshLocalModelImportCacheStatus(importRoot: importRoot));
      await _importCompanionTokenizer(
        sourceModel: source,
        importedModel: imported,
      );
      if (mounted) {
        setState(() {
          _localImportStatus = 'Ready: ${p.basename(imported.path)}';
        });
      }
      return imported;
    } catch (error) {
      if (mounted) {
        setState(() {
          _localImportStatus = 'Import failed: ${compactBody('$error')}';
        });
      }
      rethrow;
    } finally {
      if (mounted) {
        setState(() {
          _importingLocalModel = false;
        });
      }
    }
  }

  Future<void> _importCompanionTokenizer({
    required File sourceModel,
    required File importedModel,
  }) async {
    final result = await importCompanionTokenizerIfAvailable(
      sourceModel: sourceModel,
      importedModel: importedModel,
      onLog: _log,
    );
    for (final line in companionTokenizerImportLogLines(
      result,
      sourceModelPath: sourceModel.path,
    )) {
      _log(line);
    }
    if (mounted) {
      setState(() {
        _tokenizerImportStatus = companionTokenizerImportStatus(result);
      });
    }
  }

  Future<bool> _requestTokenizerReadAccessAndImport({
    required File sourceModel,
    required File importedModel,
    required String reason,
    bool force = false,
  }) async {
    final promptKey = p.normalize(importedModel.path);
    if (!force && _tokenizerPromptedModelPaths.contains(promptKey)) {
      if (mounted) {
        setState(() {
          _tokenizerImportStatus = 'Tokenizer access not granted';
        });
      }
      return false;
    }

    if (_pickingTokenizer) {
      _log('Tokenizer picker is already open');
      return false;
    }
    _tokenizerPromptedModelPaths.add(promptKey);
    if (mounted) {
      setState(() {
        _pickingTokenizer = true;
        _tokenizerImportStatus = 'Grant access to tokenizer.json';
      });
    }
    _log(
      'Select tokenizer.json for ${p.basename(sourceModel.path)} '
      'to enable prompt tokenization ($reason)',
    );

    try {
      final file = await openFile(
        initialDirectory: initialTokenizerDirectory(sourceModel.path),
        confirmButtonText: 'Use tokenizer',
        acceptedTypeGroups: tokenizerFileTypeGroups,
      );
      if (file == null) {
        if (mounted) {
          setState(() {
            _tokenizerImportStatus = 'Tokenizer access not granted';
          });
        }
        _log('Tokenizer import cancelled');
        return false;
      }
      if (p.basename(file.path) != 'tokenizer.json') {
        _log(selectedTokenizerFilenameMismatchLogLine(file.path));
      }
      final selectedTokenizer = File(file.path);
      final importResult = await importSelectedTokenizerForNative(
        sourceModel: sourceModel,
        selectedTokenizer: selectedTokenizer,
        importedModel: importedModel,
        onLog: _log,
      );
      for (final line in selectedTokenizerImportLogLines(importResult)) {
        _log(line);
      }
      if (mounted) {
        setState(() {
          _tokenizerImportStatus = selectedTokenizerImportStatus(importResult);
        });
      }
      clearAutomaticTokenizerRecoveryAttempt(
        attemptedModelPaths: _automaticTokenizerRecoveryAttemptedModelPaths,
        modelPath: importedModel.path,
      );
      return true;
    } catch (error) {
      if (mounted) {
        setState(() {
          _tokenizerImportStatus =
              'Tokenizer import failed: ${compactBody('$error')}';
        });
      }
      _log('Tokenizer import failed: $error');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _pickingTokenizer = false;
        });
      }
    }
  }

  Future<void> _chooseTokenizerForSelectedModel() async {
    final selected = selectedModelPathForAction(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    );
    if (selected == null) {
      _log('Tokenizer import skipped: no model selected');
      return;
    }

    try {
      final model = await _resolveNativeModelPath(
        selected,
        reason: 'tokenizer manual import model check',
      );
      if (model == null) {
        return;
      }
      final imported = await _requestTokenizerReadAccessAndImport(
        sourceModel: File(_lastLocalModelSourcePath ?? model.inputPath),
        importedModel: File(model.importedPath),
        reason: 'manual tokenizer import',
        force: true,
      );
      if (!imported) {
        return;
      }
      _log('Refreshing native model probe after tokenizer import');
      try {
        await _prepareModelPath(
          model.importedPath,
          updateState: true,
          useCache: false,
        );
      } catch (error) {
        _log('Tokenizer-ready probe refresh failed: $error');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _tokenizerImportStatus =
              'Tokenizer import failed: ${compactBody('$error')}';
        });
      }
      _log('Tokenizer import failed: $error');
    }
  }

  Future<void> _runCurrentMode() async {
    final initialPrompt = _currentRunPrompt;
    final blockReason = _runBlockReason();
    if (blockReason != null) {
      if (initialPrompt.isNotEmpty) {
        _log('Run blocked: $blockReason');
      }
      return;
    }

    final runRequest = _beginRunRequest();
    final runSnapshot = _currentRunRequestSnapshot();
    final target = nativeModelPathActionTarget(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    );
    if (target.usesDefaultMemoryModel) {
      _log('No model selected; using memory example model');
    }

    final requestedModelPath = target.requestedPath;
    late String modelPath;
    try {
      final nativeModel = await _resolveAndPromoteNativeModelPath(
        requestedModelPath,
        reason: 'run',
      );
      modelPath = nativeModel.importedPath;
    } catch (error) {
      if (!_shouldApplyRunUpdate(runRequest, requestedModelPath)) {
        return;
      }
      if (!mounted) return;
      _appendChatMessage(
        role: 'error',
        text: 'Model path is not usable: $error',
      );
      _log('Model path is not usable: $error');
      _scrollChatToBottom();
      return;
    }
    if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
      return;
    }

    final formatWarning = runSnapshot.formatWarning;
    if (formatWarning != null) {
      _log(formatWarning);
    }
    if (shouldLogNativeRuntimeSelection(modelPath)) {
      _log('Selected native runtime: ${_nativeFormatReadinessSummary()}');
      _log('Selected native next step: ${_nativeFormatNextStep()}');
    }

    final NativeOperationPlanPreparation operationPreparation;
    try {
      operationPreparation = await prepareNativeOperationPlan(
        snapshot: runSnapshot,
        modelPath: modelPath,
        resolvePrompt: () => _currentRunPrompt,
        initialInputPath: _currentRunInputPath,
        resolveTtsOutputPath: _resolveTtsOutputPath,
        prepareSttInputPath: _prepareSttAudioForRun,
        prepareVisionInputPath: _prepareVisionImageForRun,
        shouldContinue: () => _shouldApplyRunUpdate(runRequest, modelPath),
      );
    } catch (error) {
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      final message = nativeRunInputFailureMessage(
        runMode: runSnapshot.runMode,
        message: requestErrorMessage(error),
      );
      if (!mounted) return;
      _appendChatMessage(role: 'error', text: message);
      _log(message);
      _scrollChatToBottom();
      return;
    }
    if (operationPreparation.stale) {
      return;
    }
    if (operationPreparation.cancelled) {
      final logLine = operationPreparation.logLine;
      if (logLine != null && logLine.isNotEmpty) {
        _log(logLine);
      }
      return;
    }

    final operation = operationPreparation.operation;
    if (operation == null) {
      return;
    }
    final userChatText = _currentRunChatText;
    final AqliEdgeNativeModelPreparation preparation;
    try {
      preparation = await _prepareModelPath(modelPath, updateState: true);
    } catch (error) {
      if (error is StaleModelPreparationException) {
        _log(staleRunPreparationLogLine(modelPath));
        return;
      }
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      final message = requestErrorMessage(error);
      if (!mounted) return;
      _appendChatMessage(
        role: 'error',
        text: 'Model readiness check failed: $message',
      );
      _log('Model readiness check failed: $message');
      _scrollChatToBottom();
      return;
    }
    if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
      return;
    }
    final readiness = preparation.readiness;
    if (!readiness.ready) {
      final message = modelReadinessFailureMessage(readiness);
      if (!mounted) return;
      _appendChatMessage(role: 'error', text: 'Model is not ready: $message');
      _log('Model readiness failed: $message');
      _scrollChatToBottom();
      return;
    }
    if (shouldLogLiteRtPreviewDecode(readiness)) {
      _log(
        'Model is not fully runnable yet, but LiteRT native preview decode is available',
      );
    }

    final promptMessages = appendChatMessage(
      _messages,
      role: 'user',
      text: userChatText,
    );
    setState(() {
      _runLifecycle.activate(runRequest);
      _lastRunDiagnostics = null;
      _messages
        ..clear()
        ..addAll(promptMessages);
    });
    _scrollChatToBottom();
    _log(operation.requestLogLine);

    try {
      var runResult = await _runModelRequest(
        operation: operation,
        readiness: readiness,
      );
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      final retryResult = await recoverAndRetryNativeInput(
        runMode: runSnapshot.runMode,
        runResult: runResult,
        recoverInput: (result) => _recoverInputAfterNativeRun(
          result,
          runSnapshot,
          runRequest: runRequest,
          modelPath: modelPath,
        ),
        retryInput: (retryInputPath) => _runModelRequest(
          operation: operation.withInputPath(retryInputPath),
          readiness: readiness,
        ),
      );
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      runResult = retryResult.runResult;
      var runPresentation = retryResult.presentation;
      var currentPresentationAlreadyLogged =
          retryResult.currentPresentationAlreadyLogged;
      final tokenizerRetryResult = await recoverAndRetryNativeTokenizer(
        runMode: runSnapshot.runMode,
        runResult: runResult,
        initialPresentation: runPresentation,
        initialPresentationAlreadyLogged: currentPresentationAlreadyLogged,
        recoverTokenizer: (result) => _recoverTokenizerAfterNativeRun(
          modelPath,
          result,
          runRequest: runRequest,
        ),
        retry: () =>
            _runModelRequest(operation: operation, readiness: readiness),
      );
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      runResult = tokenizerRetryResult.runResult;
      runPresentation = tokenizerRetryResult.presentation;
      currentPresentationAlreadyLogged =
          tokenizerRetryResult.currentPresentationAlreadyLogged;
      for (final line in [
        ...retryResult.logLines,
        ...tokenizerRetryResult.logLines,
      ]) {
        _log(line);
      }
      final presentation = runPresentation.presentation;
      final response = runPresentation.responseText;
      if (!mounted) return;
      _appendChatMessage(
        role: presentation.chatRole,
        text: presentation.chatText,
      );
      final diagnostics = runPresentation.diagnostics;
      final tokenizerStatus = runPresentation.tokenizerImportStatus;
      if (diagnostics != null || tokenizerStatus != null) {
        setState(() {
          if (diagnostics != null) {
            _lastRunDiagnostics = diagnostics;
          }
          if (tokenizerStatus != null) {
            _tokenizerImportStatus = tokenizerStatus;
          }
        });
      }
      if (!currentPresentationAlreadyLogged) {
        for (final line in runPresentation.logLines) {
          _log(line);
        }
      }
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      if (runSnapshot.isTts) {
        await _handleTtsResult(
          response,
          operation.outputPath,
          outputMode: runSnapshot.ttsOutputMode,
        );
      }
    } catch (error) {
      if (error is StaleModelPreparationException) {
        _log(staleRunPreparationLogLine(modelPath));
        return;
      }
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return;
      }
      final message = requestErrorMessage(error);
      if (!mounted) return;
      _appendChatMessage(role: 'error', text: 'Request failed: $message');
      setState(() {
        _lastRunDiagnostics = null;
      });
      _log('Request failed: $message');
    } finally {
      final completion = _runLifecycle.complete(runRequest);
      if (mounted && completion.shouldApply) {
        setState(() {});
        _scrollChatToBottom();
      }
      unawaited(
        _refreshNativeRuntimeState(reason: '${runSnapshot.runMode.label} run'),
      );
    }
  }

  Future<String?> _resolveTtsOutputPath(TtsOutputMode outputMode) async {
    return resolveTtsOutputPath(outputMode: outputMode, onLog: _log);
  }

  Future<String?> _prepareSttAudioForRun() async {
    final audioPath = expandedSttAudioPath(_sttAudioPathController.text);
    if (audioPath.isEmpty) {
      return null;
    }
    final imported = await _importSttAudioForNative(audioPath);
    if (!p.equals(p.normalize(imported.path), p.normalize(audioPath))) {
      _sttAudioPathController.text = imported.path;
      _log('Typed STT audio imported for native runtime: ${imported.path}');
    }
    return imported.path;
  }

  Future<String?> _prepareVisionImageForRun() async {
    final imagePath = expandedVisionImagePath(_visionImagePathController.text);
    if (imagePath.isEmpty) {
      return null;
    }
    final imported = await _importVisionImageForNative(imagePath);
    if (!p.equals(p.normalize(imported.path), p.normalize(imagePath))) {
      _visionImagePathController.text = imported.path;
      _log('Typed Vision image imported for native runtime: ${imported.path}');
    }
    return imported.path;
  }

  Future<AqliEdgeNativeRunResult> _runModelRequest({
    required NativeOperationRequestPlan operation,
    required AqliEdgeNativeModelReadinessContract readiness,
  }) async {
    _log(operation.bridgeInvocationLog);
    return _aqli.runOperationResultWithReadinessOnNativeEdge(
      operation.request,
      readiness: readiness,
      inspectModel: false,
    );
  }

  Future<bool> _recoverTokenizerAfterNativeRun(
    String modelPath,
    AqliEdgeTextResult result, {
    required int runRequest,
  }) async {
    if (!nativeRunNeedsTokenizer(result) || isMemoryModelPath(modelPath)) {
      return false;
    }
    if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
      return false;
    }

    final importedModel = File(modelPath);
    if (!await importedModel.exists()) {
      return false;
    }

    final tokenizer = File(p.join(importedModel.parent.path, 'tokenizer.json'));
    if (await tokenizer.exists()) {
      if (mounted) {
        setState(() {
          _tokenizerImportStatus = 'Ready: tokenizer.json';
        });
      }
      _log('Tokenizer exists beside model; refreshing native model probe');
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return false;
      }
      await _prepareModelPath(modelPath, updateState: true, useCache: false);
      return true;
    }

    if (await _restoreSavedTokenizerForModelPath(modelPath)) {
      if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
        return false;
      }
      _log('Saved tokenizer restored; refreshing native model probe');
      await _prepareModelPath(modelPath, updateState: true, useCache: false);
      return true;
    }

    if (!markAutomaticTokenizerRecoveryAttempt(
      attemptedModelPaths: _automaticTokenizerRecoveryAttemptedModelPaths,
      modelPath: modelPath,
    )) {
      _log(automaticTokenizerRecoveryAlreadyAttemptedLogLine(modelPath));
      return false;
    }

    _log(
      'Native run reported tokenizer unresolved; trying Aqli-style '
      'companion tokenizer autodetect without prompting',
    );
    await _importCompanionTokenizer(
      sourceModel: File(_lastLocalModelSourcePath ?? modelPath),
      importedModel: importedModel,
    );
    if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
      return false;
    }

    if (await tokenizer.exists()) {
      _log('Tokenizer imported; refreshing native model probe');
      await _prepareModelPath(modelPath, updateState: true, useCache: false);
      return true;
    } else {
      _log(
        'Tokenizer still unresolved; import tokenizer.json beside the sandboxed '
        'model when readable native text is needed',
      );
    }
    return false;
  }

  Future<bool> _restoreSavedTokenizerForModelPath(String modelPath) async {
    final entry = findModelLibraryTokenizerRecoveryEntry(
      _modelLibraryEntries,
      source: _modelSource,
      format: _selectedFormat,
      modelPath: modelPath,
    );
    if (entry == null) {
      return false;
    }

    _log(modelLibraryTokenizerRecoveryLogLine(entry));
    return _restoreSavedModelTokenizer(entry);
  }

  Future<NativeInputRecoveryPlan?> _recoverInputAfterNativeRun(
    AqliEdgeTextResult result,
    RunRequestSnapshot runSnapshot, {
    required int runRequest,
    required String modelPath,
  }) async {
    if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
      return null;
    }
    final inputPath = result.inputPath.trim();
    if (inputPath.isEmpty) {
      return null;
    }

    try {
      if (runSnapshot.isStt) {
        final imported = await _importSttAudioForNative(inputPath);
        if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
          return null;
        }
        return _applyRecoveredSttAudioPath(
          imported.path,
          sourcePath: inputPath,
        );
      }
      if (runSnapshot.isVision) {
        final imported = await _importVisionImageForNative(inputPath);
        if (!_shouldApplyRunUpdate(runRequest, modelPath)) {
          return null;
        }
        return _applyRecoveredVisionImagePath(
          imported.path,
          sourcePath: inputPath,
        );
      }
    } catch (error) {
      _log(
        'Native input recovery failed: ${requestErrorMessage(error)}. '
        'Select the file again so macOS grants the app read access.',
      );
    }
    return null;
  }

  NativeInputRecoveryPlan? _applyRecoveredSttAudioPath(
    String recoveredPath, {
    required String sourcePath,
  }) {
    final plan = nativeInputRecoveryPlan(
      runMode: RunMode.stt,
      sourcePath: sourcePath,
      recoveredPath: recoveredPath,
    );
    if (!plan.shouldRetry) {
      return plan;
    }
    _sttAudioPathController.text = recoveredPath;
    return plan;
  }

  NativeInputRecoveryPlan? _applyRecoveredVisionImagePath(
    String recoveredPath, {
    required String sourcePath,
  }) {
    final plan = nativeInputRecoveryPlan(
      runMode: RunMode.vision,
      sourcePath: sourcePath,
      recoveredPath: recoveredPath,
    );
    if (!plan.shouldRetry) {
      return plan;
    }
    _visionImagePathController.text = recoveredPath;
    return plan;
  }

  Future<String> _modelReadinessCacheKey(String modelPath) async {
    final fileFingerprint = await modelReadinessFileFingerprint(
      modelPath: modelPath,
    );
    return modelReadinessCacheKey(
      format: _selectedFormat,
      nativeMode: _currentNativeMode,
      modelPath: modelPath,
      fileFingerprint: fileFingerprint,
    );
  }

  int _beginModelPreparationRequest() {
    return _modelPreparationLifecycle.beginRequest();
  }

  bool _isCurrentModelPreparationRequest(int request) {
    return _modelPreparationLifecycle.isCurrent(request);
  }

  int _beginRunRequest() {
    return _runLifecycle.beginRequest();
  }

  void _invalidateRunRequest() {
    _runLifecycle.invalidate();
  }

  bool _isCurrentRunRequest(int request) {
    return _runLifecycle.isCurrent(request);
  }

  bool _shouldApplyRunUpdate(int request, String modelPath) {
    if (_isCurrentRunRequest(request)) {
      return true;
    }
    _log(staleRunResultLogLine(modelPath));
    return false;
  }

  void _clearModelReadinessCache({
    bool invalidatePreparation = true,
    bool? invalidateRun,
  }) {
    if (invalidatePreparation) {
      _beginModelPreparationRequest();
    }
    if (invalidateRun ?? invalidatePreparation) {
      _invalidateRunRequest();
    }
    _readinessCacheKey = null;
    _readinessCacheProbe = null;
    _readinessCacheDiagnostics = null;
    _warmModelCacheKey = null;
    _warmModelStatus = idleStatus;
    _warmingModel = false;
  }

  Future<void> _warmSelectedModelCache({bool force = true}) async {
    final selected = selectedModelPathForAction(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    );
    if (selected == null) {
      final message = warmModelNoSelectionMessage();
      _log(message.logLine);
      if (mounted) {
        setState(() {
          _warmModelStatus = message.status;
        });
      }
      return;
    }
    final request = _beginModelPreparationRequest();
    if (mounted) {
      setState(() {
        _warmingModel = true;
        _warmModelStatus = preparingModelStatus(selected);
      });
    }
    try {
      final nativeModel = await _resolveAndPromoteNativeModelPath(
        selected,
        reason: 'warm model cache',
      );
      if (!_isCurrentModelPreparationRequest(request)) {
        _log(staleModelPreparationLogLine(selected));
        return;
      }
      final cacheKey = await _modelReadinessCacheKey(nativeModel.importedPath);
      if (!_isCurrentModelPreparationRequest(request)) {
        _log(staleModelPreparationLogLine(selected));
        return;
      }
      if (!force && _warmModelCacheKey == cacheKey) {
        _log(warmModelAlreadyWarmLogLine(nativeModel.importedPath));
        return;
      }
      await _prepareModelPath(
        nativeModel.importedPath,
        updateState: true,
        useCache: !force,
        preparationRequest: request,
      );
    } catch (error) {
      if (!_isCurrentModelPreparationRequest(request)) {
        _log(staleModelPreparationLogLine(selected));
        return;
      }
      final message = requestErrorMessage(error);
      final warmMessage = warmModelSkippedMessage(message);
      _log(warmMessage.logLine);
      if (mounted) {
        setState(() {
          _warmingModel = false;
          _warmModelStatus = warmMessage.status;
        });
      }
    }
  }

  Future<void> _releaseNativeModelCache({
    String reason = 'manual release',
  }) async {
    try {
      await _aqli.releaseModelCacheOnNativeEdge();
      if (mounted) {
        setState(() {
          _warmingModel = false;
          _warmModelCacheKey = null;
          _warmModelStatus = releasedWarmModelStatus();
        });
      }
      _log('Native model cache released: $reason');
    } catch (error) {
      final message = requestErrorMessage(error);
      if (mounted) {
        setState(() {
          _warmModelStatus = releaseWarmModelFailedStatus(message);
        });
      }
      _log('Native model cache release failed: $message');
    } finally {
      unawaited(_refreshNativeRuntimeState(reason: reason));
    }
  }

  Future<AqliEdgeNativeModelPreparation> _prepareModelPath(
    String modelPath, {
    required bool updateState,
    bool useCache = true,
    bool allowImportRetry = true,
    int? preparationRequest,
  }) async {
    final request =
        preparationRequest ??
        (updateState
            ? _beginModelPreparationRequest()
            : _modelPreparationLifecycle.currentRequestId);
    await _restoreSavedTokenizerBeforeModelPreparation(
      modelPath,
      preparationRequest: request,
      updateState: updateState,
    );
    if (updateState && !_isCurrentModelPreparationRequest(request)) {
      throw StaleModelPreparationException(modelPath);
    }
    final cacheKey = await _modelReadinessCacheKey(modelPath);
    if (updateState && !_isCurrentModelPreparationRequest(request)) {
      throw StaleModelPreparationException(modelPath);
    }
    final cached = useCache
        ? cachedModelPreparationResult(
            modelPath: modelPath,
            cacheKey: cacheKey,
            readinessCacheKey: _readinessCacheKey,
            readinessCacheProbe: _readinessCacheProbe,
            readinessCacheDiagnostics: _readinessCacheDiagnostics,
            warmModelCacheKey: _warmModelCacheKey,
            readinessForProbe: (probe) =>
                _nativeModelReadinessContractFor(modelPath, probe: probe),
          )
        : null;
    if (cached != null) {
      final preparation = cached.preparation;
      if (updateState &&
          mounted &&
          _isCurrentModelPreparationRequest(request)) {
        final tokenizerStatus = tokenizerImportStatusForProbe(cached.probe);
        setState(() {
          _modelProbe = cached.probe;
          _adapterDiagnostics = cached.diagnostics;
          _probingModel = false;
          _warmingModel = false;
          if (tokenizerStatus != null) {
            _tokenizerImportStatus = tokenizerStatus;
          }
        });
      }
      if (!updateState || _isCurrentModelPreparationRequest(request)) {
        _log(cached.logLine);
      }
      return preparation;
    }
    if (updateState && mounted && _isCurrentModelPreparationRequest(request)) {
      setState(() {
        _probingModel = true;
        _warmingModel = true;
        _warmModelStatus = preparingModelStatus(modelPath);
      });
    }
    try {
      final preparation = await _aqli.prepareModelPathOnNativeEdge(
        modelPath: modelPath,
        format: _selectedFormat,
        mode: _currentNativeMode,
      );
      if (updateState && !_isCurrentModelPreparationRequest(request)) {
        throw StaleModelPreparationException(modelPath);
      }
      if (allowImportRetry) {
        final retryModelPath = await _modelPathForNativeAccessRetry(
          modelPath,
          preparation,
        );
        if (updateState && !_isCurrentModelPreparationRequest(request)) {
          throw StaleModelPreparationException(modelPath);
        }
        if (retryModelPath != null && retryModelPath != modelPath) {
          _setModelPath(
            retryModelPath,
            source: ModelSource.local,
            probe: false,
            invalidatePreparation: false,
          );
          return _prepareModelPath(
            retryModelPath,
            updateState: updateState,
            useCache: false,
            allowImportRetry: false,
            preparationRequest: request,
          );
        }
      }
      final preparationUpdate = modelPreparationStateUpdate(
        preparation: preparation,
        modelPath: modelPath,
        cacheKey: cacheKey,
      );
      if (updateState && !_isCurrentModelPreparationRequest(request)) {
        throw StaleModelPreparationException(modelPath);
      }
      if (updateState && mounted) {
        setState(() {
          _modelProbe = preparationUpdate.probe;
          _adapterDiagnostics = preparationUpdate.diagnostics;
          _probingModel = false;
          _warmingModel = false;
          final warmState = preparationUpdate.warmState;
          if (warmState != null) {
            _warmModelCacheKey = warmState.cacheKey;
            _warmModelStatus = warmState.status;
          }
          final tokenizerStatus = preparationUpdate.tokenizerImportStatus;
          if (tokenizerStatus != null) {
            _tokenizerImportStatus = tokenizerStatus;
          }
        });
      }
      _readinessCacheKey = preparationUpdate.readinessCacheKey;
      _readinessCacheProbe = preparationUpdate.readinessCacheProbe;
      _readinessCacheDiagnostics = preparationUpdate.readinessCacheDiagnostics;
      for (final line in preparationUpdate.logLines) {
        _log(line);
      }
      unawaited(_refreshNativeRuntimeState(reason: 'model preparation'));
      return preparation;
    } catch (error) {
      if (error is StaleModelPreparationException) {
        rethrow;
      }
      final failureUpdate = modelPreparationFailureStateUpdate(
        requestErrorMessage(error),
      );
      if (updateState && !_isCurrentModelPreparationRequest(request)) {
        _log(staleModelPreparationLogLine(modelPath));
        rethrow;
      }
      _readinessCacheKey = failureUpdate.readinessCacheKey;
      _readinessCacheProbe = failureUpdate.readinessCacheProbe;
      _readinessCacheDiagnostics = failureUpdate.readinessCacheDiagnostics;
      if (updateState && mounted) {
        setState(() {
          _modelProbe = failureUpdate.probe;
          _adapterDiagnostics = failureUpdate.diagnostics;
          _warmModelCacheKey = failureUpdate.warmModelCacheKey;
          _warmModelStatus = failureUpdate.warmModelStatus;
          _probingModel = failureUpdate.probingModel;
          _warmingModel = failureUpdate.warmingModel;
        });
      }
      unawaited(_refreshNativeRuntimeState(reason: 'failed model preparation'));
      rethrow;
    }
  }

  Future<void> _restoreSavedTokenizerBeforeModelPreparation(
    String modelPath, {
    required int preparationRequest,
    required bool updateState,
  }) async {
    if (isMemoryModelPath(modelPath)) {
      return;
    }
    if (updateState && !_isCurrentModelPreparationRequest(preparationRequest)) {
      throw StaleModelPreparationException(modelPath);
    }

    final importedModel = File(modelPath);
    final tokenizer = File(p.join(importedModel.parent.path, 'tokenizer.json'));
    if (await tokenizer.exists()) {
      return;
    }

    await _restoreSavedTokenizerForModelPath(modelPath);
    if (updateState && !_isCurrentModelPreparationRequest(preparationRequest)) {
      throw StaleModelPreparationException(modelPath);
    }
  }

  Future<String?> _modelPathForNativeAccessRetry(
    String modelPath,
    AqliEdgeNativeModelPreparation preparation,
  ) async {
    final retry = nativeAccessRetryDecision(
      modelPath: modelPath,
      preparation: preparation,
      isFileAccessPermissionError: isFileAccessPermissionError,
    );
    if (!retry.shouldRetry) {
      return null;
    }

    _log(retry.logLine!);
    return _importModelPathWithAccessFallback(
      modelPath,
      source: ModelSource.local,
      reason: 'native probe access retry',
    );
  }

  Future<void> _probeSelectedModel() async {
    final selected = selectedModelPathForAction(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    );
    if (selected == null) {
      if (!mounted) return;
      setState(() {
        _modelProbe = null;
        _adapterDiagnostics = null;
        _clearModelReadinessCache();
      });
      _log('Model probe skipped: no model selected');
      return;
    }

    final request = _beginModelPreparationRequest();
    if (mounted) {
      setState(() {
        _probingModel = true;
      });
    }
    try {
      final nativeModel = await _resolveAndPromoteNativeModelPath(
        selected,
        reason: 'model probe',
      );
      if (!_isCurrentModelPreparationRequest(request)) {
        _log(staleModelPreparationLogLine(selected));
        return;
      }
      final preparation = await _prepareModelPath(
        nativeModel.importedPath,
        updateState: true,
        useCache: false,
        preparationRequest: request,
      );
      final probe = preparation.probe;
      if (probe != null) {
        await _rememberModelLibraryProbeMetadata(
          modelPath:
              normalizedModelPath(_modelPath) ?? nativeModel.importedPath,
          probe: probe,
        );
      }
    } catch (error) {
      if (!_isCurrentModelPreparationRequest(request)) {
        _log(staleModelPreparationLogLine(selected));
        return;
      }
      if (!mounted) return;
      final failedProbe = failedModelProbeForProbeError(
        error: error,
        modelPath: selected,
        selectedFormat: _selectedFormat,
        nativeMode: _currentNativeMode,
      );
      setState(() {
        _probingModel = false;
        _adapterDiagnostics = null;
        _clearModelReadinessCache();
        _modelProbe = failedProbe;
      });
      _log('Model probe failed: $error');
      await _rememberModelLibraryProbeMetadata(
        modelPath: normalizedModelPath(_modelPath) ?? selected,
        probe: failedProbe,
      );
    }
  }

  Future<void> _handleTtsResult(
    String response,
    String? requestedPath, {
    required TtsOutputMode outputMode,
  }) async {
    final audioPath = await resolveProducedTtsAudioPath(
      response: response,
      requestedPath: requestedPath,
    );
    final action = ttsAudioActionForResult(
      outputMode: outputMode,
      audioPath: audioPath,
    );

    if (action.shouldShowError) {
      _log(action.logLine);
      if (mounted) {
        _appendChatMessage(
          role: 'error',
          text: action.errorMessage ?? missingTtsAudioMessage,
        );
      }
      return;
    }

    if (!action.shouldPlay) {
      _log(action.logLine);
      return;
    }

    await _audioPlayer.stop();
    await _audioPlayer.play(DeviceFileSource(action.audioPath!));
    _lastTtsPlaybackAudioPath = action.audioPath;
    unawaited(_refreshTtsPlaybackAudioCacheStatus());
    _log(action.logLine);
  }

  void _setDownloadProgress(
    double completedFiles,
    int fileCount,
    String filename, {
    bool skipped = false,
  }) {
    final progress = downloadProgressState(
      completedFiles: completedFiles,
      fileCount: fileCount,
      filename: filename,
      skipped: skipped,
    );
    if (!mounted || progress == null) {
      return;
    }
    setState(() {
      _downloadProgress = progress.progress;
      _downloadStatus = progress.status;
    });
  }

  void _appendChatMessage({required String role, required String text}) {
    final nextMessages = appendChatMessage(_messages, role: role, text: text);
    if (!mounted) {
      _messages
        ..clear()
        ..addAll(nextMessages);
      return;
    }
    setState(() {
      _messages
        ..clear()
        ..addAll(nextMessages);
    });
  }

  void _log(String message) {
    debugPrint('[aqli_edge_example] $message');
    final nextLogs = appendActivityLogEntry(_logs, message);
    if (!mounted) {
      _logs
        ..clear()
        ..addAll(nextLogs);
      return;
    }
    setState(() {
      _logs
        ..clear()
        ..addAll(nextLogs);
    });
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chatScrollController.hasClients) {
        return;
      }
      _chatScrollController.animateTo(
        _chatScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _promoteNativeModelPathSelection(
    NativeModelPathState state, {
    required String reason,
  }) {
    if (!shouldPromoteNativeModelPathSelection(
      selectedModelPath: _modelPath,
      state: state,
    )) {
      return;
    }
    _setModelPath(
      state.importedPath,
      source: state.source,
      probe: false,
      invalidatePreparation: false,
    );
    _log(nativeModelPathPromotedLogLine(state, reason: reason));
  }

  void _setModelPath(
    String? path, {
    required ModelSource source,
    bool probe = true,
    bool invalidatePreparation = true,
    bool rememberSelection = true,
  }) {
    final previousPath = _modelPath;
    final selection = modelPathStateForValue(
      path,
      fallbackFormat: _selectedFormat,
    );
    if (!mounted) {
      if (selection.path != null) {
        _modelPathController.text = selection.path!;
      }
      return;
    }
    setState(() {
      _modelSource = source;
      _modelPath = selection.path;
      _modelLabel = selection.label;
      _modelProbe = null;
      _adapterDiagnostics = null;
      _clearModelReadinessCache(invalidatePreparation: invalidatePreparation);
      if (previousPath != selection.path) {
        _automaticTokenizerRecoveryAttemptedModelPaths.clear();
      }
      if (selection.path != null) {
        _selectedFormat = selection.format;
        _modelPathController.text = selection.path!;
      } else {
        _modelPathController.clear();
      }
    });
    if (selection.path == null) {
      unawaited(_releaseNativeModelCache(reason: 'model path cleared'));
    } else if (probe) {
      unawaited(_probeSelectedModel());
    }
    if (previousPath != selection.path) {
      unawaited(_refreshLocalModelImportCacheStatus());
    }
    if (rememberSelection && selection.path != null) {
      unawaited(
        _rememberModelLibrarySelection(
          path: selection.path!,
          label: selection.label,
          source: source,
          format: selection.format,
        ),
      );
    }
  }

  Future<void> _rememberModelLibrarySelection({
    required String path,
    required ModelSource source,
    required AqliEdgeModelFormat format,
    String? label,
  }) async {
    if (isMemoryModelPath(path)) {
      return;
    }
    final identity = _remoteIdentityFor(source);
    final localImportMetadata = source == ModelSource.local
        ? await _loadLocalModelImportMetadata(path)
        : null;
    try {
      final support = await getApplicationSupportDirectory();
      final result = await rememberModelLibraryEntry(
        rootDir: modelLibraryRootDirectory(support),
        entry: ModelLibraryEntry.selection(
          source: source,
          format: format,
          modelPath: path,
          label: label,
          provider: identity?.provider,
          sourceId: identity?.sourceId,
          originalPath: localImportMetadata?.originalPath,
          modelBytes: localImportMetadata?.bytes,
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(result.library);
        _modelLibraryEntries = result.library.entries;
      });
      _log(
        modelLibraryUpdatedLogLine(result.entry, result.library.entries.length),
      );
      unawaited(_refreshLocalModelImportCacheStatus());
    } catch (error) {
      _log('Model library update skipped: $error');
    }
  }

  Future<void> _rememberModelLibraryProbeMetadata({
    required String modelPath,
    required AqliEdgeModelProbe probe,
  }) async {
    final normalized = normalizedModelPath(modelPath);
    if (normalized == null || isMemoryModelPath(normalized)) {
      return;
    }
    final existing = findModelLibraryEntry(
      _modelLibraryEntries,
      source: _modelSource,
      format: _selectedFormat,
      modelPath: normalized,
    );
    final source = existing?.source ?? _modelSource;
    final format = existing?.format ?? _selectedFormat;
    final identity = existing == null ? _remoteIdentityFor(source) : null;
    final localImportMetadata = source == ModelSource.local && existing == null
        ? await _loadLocalModelImportMetadata(normalized)
        : null;
    final probeSummary = modelProbeSummary(
      probingModel: false,
      selectedFormat: format,
      nativeMode: _currentNativeMode,
      probe: probe,
      readinessCacheProbe: _readinessCacheProbe,
    );
    final tokenizerPath = _normalSavedTokenizerPath(probe.modelTokenizerPath);
    final entry =
        existing?.copyWith(
          probeSummary: probeSummary,
          tokenizerPath: tokenizerPath,
          clearTokenizerPath: tokenizerPath == null,
        ) ??
        ModelLibraryEntry.selection(
          source: source,
          format: format,
          modelPath: normalized,
          provider: identity?.provider,
          sourceId: identity?.sourceId,
          originalPath: localImportMetadata?.originalPath,
          modelBytes: localImportMetadata?.bytes,
          tokenizerPath: tokenizerPath,
          probeSummary: probeSummary,
        );
    try {
      final support = await getApplicationSupportDirectory();
      final result = await rememberModelLibraryEntry(
        rootDir: modelLibraryRootDirectory(support),
        entry: entry,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(result.library);
        _modelLibraryEntries = result.library.entries;
      });
      _log(modelLibraryProbeUpdatedLogLine(result.entry));
    } catch (error) {
      _log('Saved model probe update skipped: $error');
    }
  }

  String? _normalSavedTokenizerPath(String? value) {
    final tokenizerPath = normalizedModelPath(value);
    if (tokenizerPath == null) {
      return null;
    }
    final lower = tokenizerPath.toLowerCase();
    return lower == 'unresolved' || lower == 'none' ? null : tokenizerPath;
  }

  Future<Directory> _modelLibraryRootDirectory() async {
    final support = await getApplicationSupportDirectory();
    return modelLibraryRootDirectory(support);
  }

  LocalModelImportMetadata? _localModelImportMetadataFor(String? path) {
    final normalized = normalizedModelPath(path);
    if (normalized == null) {
      return null;
    }
    return _localModelImportMetadataByPath[p.normalize(normalized)];
  }

  Future<LocalModelImportMetadata?> _loadLocalModelImportMetadata(
    String? path,
  ) async {
    final normalized = normalizedModelPath(path);
    if (normalized == null || isMemoryModelPath(normalized)) {
      return null;
    }
    final key = p.normalize(normalized);
    final cached = _localModelImportMetadataByPath[key];
    if (cached != null) {
      return cached;
    }
    final metadata = await readLocalModelImportManifest(File(normalized));
    if (metadata == null) {
      return null;
    }
    if (mounted) {
      setState(() {
        _localModelImportMetadataByPath[key] = metadata;
      });
    } else {
      _localModelImportMetadataByPath[key] = metadata;
    }
    _log(
      'Loaded local model import manifest: '
      '${localModelImportManifestFile(File(normalized)).path}',
    );
    return metadata;
  }

  String? _selectedLocalModelImportDetails(ModelLibraryEntry? selectedEntry) {
    return selectedLocalModelImportDetails(
      selectedEntry: selectedEntry,
      metadata: _localModelImportMetadataFor(_modelPath),
    );
  }

  void _useLatestSavedModel() {
    final entry = latestModelLibraryEntry(
      ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: _modelLibraryEntries,
        updatedAt: DateTime.now().toUtc(),
      ),
      preferredFormat: _selectedFormat,
    );
    if (entry == null) {
      _log(modelLibraryNoSavedModelLogLine());
      _showStatusSnackBar(modelLibraryNoSavedModelLogLine());
      return;
    }
    _useSavedModel(entry);
  }

  void _useSavedModel(ModelLibraryEntry entry) {
    _selectSavedModel(entry, feedback: true);
  }

  bool _selectEdgeDirectoryModelForFormatChange({
    required AqliEdgeModelFormat format,
    required ModelLibraryEntry? previousSavedModelEntry,
  }) {
    final hasCurrentModel =
        normalizedModelPath(_modelPath) != null ||
        normalizedModelPath(_modelPathController.text) != null;
    final previousWasEdgeModel =
        previousSavedModelEntry?.provider == modelLibraryEdgeDirectoryProvider;
    if (hasCurrentModel && !previousWasEdgeModel) {
      return false;
    }

    final entry = latestAqliEdgeDirectoryModelLibraryEntry(
      ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: _modelLibraryEntries,
        updatedAt: DateTime.now().toUtc(),
      ),
      preferredFormat: format,
      fallbackToAnyFormat: false,
    );
    if (entry == null) {
      if (previousWasEdgeModel) {
        _log(aqliEdgeDirectoryFormatSelectionMissLogLine(format));
      }
      return false;
    }
    if (previousSavedModelEntry?.key == entry.key) {
      return false;
    }
    _selectSavedModel(
      entry,
      feedback: false,
      logLine: aqliEdgeDirectoryFormatSelectedLogLine(entry),
    );
    return true;
  }

  void _selectSavedModel(
    ModelLibraryEntry entry, {
    required bool feedback,
    String? logLine,
  }) {
    _applySavedModelSourceFields(entry);
    _setModelPath(
      entry.modelPath,
      source: entry.source,
      probe: false,
      rememberSelection: false,
    );
    final message = logLine ?? modelLibraryUseLatestLogLine(entry);
    _log(message);
    if (feedback) {
      _showStatusSnackBar(message);
    }
    if (entry.source.isRemote) {
      unawaited(_refreshRemoteCacheStatus());
    }
    unawaited(_prepareSavedModelSelection(entry));
  }

  Future<void> _prepareSavedModelSelection(ModelLibraryEntry entry) async {
    await _restoreSavedModelTokenizer(entry);
    if (!_isCurrentSavedModelSelection(entry)) {
      return;
    }
    await _probeSelectedModel();
  }

  bool _isCurrentSavedModelSelection(ModelLibraryEntry entry) {
    return _modelSource == entry.source &&
        _selectedFormat == entry.format &&
        p.equals(p.normalize(_modelPath ?? ''), p.normalize(entry.modelPath));
  }

  Future<bool> _restoreSavedModelTokenizer(ModelLibraryEntry entry) async {
    final modelPath = normalizedModelPath(entry.modelPath);
    if (modelPath == null || isMemoryModelPath(modelPath)) {
      return false;
    }
    final tokenizerPath = normalizedModelPath(entry.tokenizerPath);
    if (tokenizerPath != null) {
      final result = await restoreKnownTokenizerForNative(
        sourceModel: File(entry.originalPath ?? modelPath),
        knownTokenizer: File(tokenizerPath),
        importedModel: File(modelPath),
        onLog: _log,
      );
      if (result == null) {
        _log('Saved tokenizer metadata is not readable: $tokenizerPath');
        await _clearSavedModelTokenizerMetadata(
          entry,
          staleTokenizerPath: tokenizerPath,
        );
        return false;
      }
      for (final line in selectedTokenizerImportLogLines(result)) {
        _log(line);
      }
      if (mounted && _isCurrentSavedModelSelection(entry)) {
        setState(() {
          _tokenizerImportStatus = selectedTokenizerImportStatus(result);
        });
      }
      clearAutomaticTokenizerRecoveryAttempt(
        attemptedModelPaths: _automaticTokenizerRecoveryAttemptedModelPaths,
        modelPath: modelPath,
      );
      return true;
    }

    final originalPath = normalizedModelPath(entry.originalPath);
    if (originalPath == null || p.equals(originalPath, modelPath)) {
      return false;
    }
    await _importCompanionTokenizer(
      sourceModel: File(originalPath),
      importedModel: File(modelPath),
    );
    final tokenizer = File(
      p.join(File(modelPath).parent.path, 'tokenizer.json'),
    );
    final restored = await tokenizer.exists();
    if (restored) {
      clearAutomaticTokenizerRecoveryAttempt(
        attemptedModelPaths: _automaticTokenizerRecoveryAttemptedModelPaths,
        modelPath: modelPath,
      );
    }
    return restored;
  }

  Future<void> _clearSavedModelTokenizerMetadata(
    ModelLibraryEntry entry, {
    required String staleTokenizerPath,
  }) async {
    try {
      final support = await getApplicationSupportDirectory();
      final result = await rememberModelLibraryEntry(
        rootDir: modelLibraryRootDirectory(support),
        entry: entry.copyWith(
          clearProbeSummary: true,
          clearTokenizerPath: true,
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(result.library);
        _modelLibraryEntries = result.library.entries;
      });
      _log(modelLibraryStaleTokenizerClearedLogLine(entry, staleTokenizerPath));
    } catch (error) {
      _log('Stale tokenizer metadata cleanup skipped: $error');
    }
  }

  ModelLibraryEntry? _selectedSavedModelEntry() {
    final modelPath = normalizedModelPath(_modelPath);
    if (modelPath == null) {
      return null;
    }
    return findModelLibraryEntry(
      _modelLibraryEntries,
      source: _modelSource,
      format: _selectedFormat,
      modelPath: modelPath,
    );
  }

  Future<void> _forgetCurrentSavedModel() async {
    final modelPath = normalizedModelPath(_modelPath);
    if (modelPath == null) {
      final message = modelLibraryNoSavedModelLogLine();
      _log(message);
      _showStatusSnackBar(message);
      return;
    }
    final selectedEntry = findModelLibraryEntry(
      _modelLibraryEntries,
      source: _modelSource,
      format: _selectedFormat,
      modelPath: modelPath,
    );
    if (selectedEntry == null) {
      final message = modelLibraryForgetMissLogLine(modelPath);
      _log(message);
      _showStatusSnackBar(message);
      return;
    }
    try {
      final support = await getApplicationSupportDirectory();
      final result = await forgetModelLibraryEntry(
        rootDir: modelLibraryRootDirectory(support),
        source: _modelSource,
        format: _selectedFormat,
        modelPath: modelPath,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(result.library);
        _modelLibraryEntries = result.library.entries;
      });
      final removed = result.removedEntry;
      final message = removed == null
          ? modelLibraryForgetMissLogLine(modelPath)
          : modelLibraryForgotLogLine(removed, result.library.entries.length);
      _log(message);
      _showStatusSnackBar(message);
      unawaited(_refreshLocalModelImportCacheStatus());
    } catch (error) {
      _log('Model library forget skipped: $error');
      _showStatusSnackBar('Model library forget skipped');
    }
  }

  Future<void> _cleanMissingSavedModels() async {
    if (_modelLibraryEntries.isEmpty) {
      final message = modelLibraryNoSavedModelLogLine();
      _log(message);
      _showStatusSnackBar(message);
      return;
    }
    try {
      final support = await getApplicationSupportDirectory();
      final result = await pruneMissingModelLibraryEntries(
        rootDir: modelLibraryRootDirectory(support),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _modelLibraryStatus = modelLibraryStatus(result.library);
        _modelLibraryEntries = result.library.entries;
      });
      final message = modelLibraryPrunedLogLine(result);
      _log(message);
      _showStatusSnackBar(message);
      unawaited(_refreshLocalModelImportCacheStatus());
    } catch (error) {
      _log('Saved model cleanup skipped: $error');
      _showStatusSnackBar('Saved model cleanup skipped');
    }
  }

  Future<void> _cleanOrphanedLocalModelImports() async {
    try {
      setState(() {
        _importingLocalModel = true;
        _localImportStatus = 'Cleaning local model imports...';
      });

      final importRoot = await _localModelImportRootDirectory();
      final result = await pruneLocalModelImportCache(
        importRoot: importRoot,
        preservePaths: _preservedLocalModelImportPaths(),
      );
      if (!mounted) {
        return;
      }
      final message = localModelImportCacheCleanupLogLine(result);
      setState(() {
        _localImportStatus = result.removedAny
            ? message
            : 'No orphaned local imports found';
      });
      _log(message);
      _showStatusSnackBar(message);
      unawaited(_refreshLocalModelImportCacheStatus(importRoot: importRoot));
    } catch (error) {
      if (!mounted) {
        return;
      }
      _log('Local model import cleanup skipped: $error');
      _showStatusSnackBar('Local import cleanup skipped');
      setState(() {
        _localImportStatus = 'Cleanup skipped: ${compactBody('$error')}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _importingLocalModel = false;
        });
      }
    }
  }

  Set<String> _preservedLocalModelImportPaths() {
    return preservedLocalModelImportPaths(
      selectedModelPath: _modelPath,
      typedModelPath: _modelPathController.text,
      savedModels: _modelLibraryEntries,
    );
  }

  Future<void> _copyModelPath() async {
    if (hasPendingModelPathClear(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    )) {
      _log(modelPathClearPendingMessage);
      _showStatusSnackBar(modelPathClearPendingMessage);
      return;
    }
    final modelPath = selectedModelPathForAction(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    );
    if (modelPath == null) {
      _log(modelPathCopyUnavailableMessage);
      _showStatusSnackBar(modelPathCopyUnavailableMessage);
      return;
    }
    final message = modelPathCopiedMessage(modelPath);
    final result = await copyTextToClipboard(
      text: modelPath,
      successLogMessage: message,
      successFeedbackMessage: message,
      failureLogPrefix: 'Model path copy failed',
      failureFeedbackMessage: modelPathCopyFailedMessage,
    );
    _reportClipboardAction(result);
  }

  Future<void> _pasteModelPath() async {
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      final modelPath = normalizedClipboardModelPath(clipboard?.text);
      if (modelPath == null) {
        _log(modelPathPasteUnavailableMessage);
        _showStatusSnackBar(modelPathPasteUnavailableMessage);
        return;
      }
      final expandedModelPath = expandUserHomeModelPath(
        modelPath,
        homeDirectory: Platform.environment['HOME'],
      );
      final previousSource = _modelSource;
      final nextSource = sourceForPastedModelPath(
        currentSource: _modelSource,
        modelPath: expandedModelPath,
      );
      _modelPathController.text = expandedModelPath;
      _applyTypedModelPath(expandedModelPath, sourceOverride: nextSource);
      final message = modelPathPastedMessage(expandedModelPath);
      _log(message);
      if (expandedModelPath != modelPath) {
        _log('Expanded pasted model path: $expandedModelPath');
      }
      if (previousSource != nextSource) {
        _log('Model source changed: ${nextSource.label} (pasted path)');
      }
      _showStatusSnackBar(message);
    } catch (error) {
      _log('Model path paste failed: $error');
      _showStatusSnackBar(modelPathPasteFailedMessage);
    }
  }

  void _applySavedModelSourceFields(ModelLibraryEntry entry) {
    final sourceId = entry.sourceId?.trim();
    if (sourceId == null || sourceId.isEmpty) {
      return;
    }
    switch (entry.source) {
      case ModelSource.huggingFace:
        _hfRepositoryController.text = sourceId;
        break;
      case ModelSource.kaggle:
        _kaggleHandleController.text = sourceId;
        break;
      case ModelSource.local:
        break;
    }
  }

  void _applyTypedModelPath(String value, {ModelSource? sourceOverride}) {
    final previousPath = _modelPath;
    final selection = modelPathStateForValue(
      value,
      fallbackFormat: _selectedFormat,
    );
    final nextSource =
        sourceOverride ??
        sourceForModelPathInput(currentSource: _modelSource, modelPath: value);
    setState(() {
      _modelSource = nextSource;
      _modelPath = selection.path;
      _modelLabel = selection.label;
      _modelProbe = null;
      _adapterDiagnostics = null;
      _clearModelReadinessCache();
      if (previousPath != selection.path) {
        _automaticTokenizerRecoveryAttemptedModelPaths.clear();
      }
      if (selection.path != null) {
        _selectedFormat = selection.format;
      }
    });
    if (nextSource.isRemote) {
      _scheduleRemoteCacheStatusRefresh();
    }
  }

  void _applyTypedDownloadDirectory(String value) {
    final directory = downloadDirectoryTextState(value);
    setState(() {
      _downloadDirectoryPath = directory.path;
      if (directory.status != null) {
        _downloadStatus = directory.status!;
      }
    });
    if (_modelSource.isRemote) {
      _scheduleRemoteCacheStatusRefresh();
    }
  }

  void _setDownloadDirectory(
    Directory dir, {
    String status = downloadDirectorySelectedStatus,
  }) {
    if (!mounted) return;
    setState(() {
      _downloadDirectoryPath = dir.path;
      _downloadDirectoryController.text = dir.path;
      _downloadStatus = status;
    });
  }

  AqliEdgeNativeOperationRequestContract? _nativeOperationRequestContractFor(
    String modelPath, {
    String? prompt,
  }) {
    final info = _nativeInfo;
    if (info == null) {
      return null;
    }
    final runSnapshot = _currentRunRequestSnapshot();
    return info.operationRequestContractFor(
      runSnapshot.edgeOperationRequest(
        prompt: prompt ?? _currentRunPrompt,
        modelPath: modelPath,
      ),
      _delegates,
    );
  }

  AqliEdgeNativeModelReadinessContract? _nativeModelReadinessContractFor(
    String modelPath, {
    AqliEdgeModelProbe? probe,
    String? prompt,
  }) {
    return _nativeOperationRequestContractFor(
      modelPath,
      prompt: prompt,
    )?.readinessWithProbe(probe);
  }

  String? _runBlockReason() {
    return _currentChatActionState().blockReason;
  }

  ChatActionState _currentChatActionState() {
    final candidate = selectedModelPathOrDefault(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
    );
    return chatActionState(
      runMode: _runMode,
      typedModelPath: _modelPathController.text,
      selectedModelPath: _modelPath,
      sttAudioPath: _sttAudioPathController.text,
      sttAudioImportRootPath: _sttAudioImportRootPath,
      visionImagePath: _visionImagePathController.text,
      visionImageImportRootPath: _visionImageImportRootPath,
      running: _running,
      downloading: _downloading,
      importingLocalModel: _importingLocalModel,
      pickingModel: _pickingModel,
      pickingModelDirectory: _pickingModelDirectory,
      pickingDownloadDirectory: _pickingDownloadDirectory,
      pickingTokenizer: _pickingTokenizer,
      pickingSttAudio: _pickingSttAudio,
      pickingVisionImage: _pickingVisionImage,
      loadingRuntime: _loadingRuntime,
      requestContract: _nativeOperationRequestContractFor(candidate),
      probingModel: _probingModel,
      probe: _modelProbe,
    );
  }

  String _nativeFormatReadinessSummary() {
    return nativeFormatReadinessSummary(
      loadingRuntime: _loadingRuntime,
      nativeInfo: _nativeInfo,
      selectedFormat: _selectedFormat,
      nativeMode: _currentNativeMode,
      delegates: _delegates,
    );
  }

  SttAudioPathState _sttAudioPathState() {
    return sttAudioPathState(
      runMode: _runMode,
      audioPath: _sttAudioPathController.text,
      sttAudioImportRootPath: _sttAudioImportRootPath,
    );
  }

  VisionImagePathState _visionImagePathState() {
    return visionImagePathState(
      runMode: _runMode,
      imagePath: _visionImagePathController.text,
      visionImageImportRootPath: _visionImageImportRootPath,
    );
  }

  String _nativeFormatNextStep() {
    return nativeFormatNextStep(
      loadingRuntime: _loadingRuntime,
      nativeInfo: _nativeInfo,
      selectedFormat: _selectedFormat,
      nativeMode: _currentNativeMode,
      delegates: _delegates,
    );
  }

  void _logSelectedNativeReadiness() {
    _log('Native operation readiness: ${_nativeFormatReadinessSummary()}');
    _log('Native operation next step: ${_nativeFormatNextStep()}');
  }

  String _modelProbeSummary() {
    return modelProbeSummary(
      probingModel: _probingModel,
      selectedFormat: _selectedFormat,
      nativeMode: _currentNativeMode,
      probe: _modelProbe,
      readinessCacheProbe: _readinessCacheProbe,
    );
  }

  String? _directFfiCacheStatus() {
    final info = _nativeInfo;
    return info == null ? null : directFfiModelCacheLabel(info);
  }

  String _adapterDiagnosticsSummary() {
    return adapterDiagnosticsSummary(_adapterDiagnostics);
  }

  String _modelSegmentSummary() {
    return modelSegmentSummary(
      probe: _modelProbe,
      diagnostics: _adapterDiagnostics,
    );
  }

  String _decodePlanSummary() {
    return decodePlanSummary(
      probe: _modelProbe,
      diagnostics: _adapterDiagnostics,
    );
  }

  String _adapterChecksSummary() {
    return adapterChecksSummary(_adapterDiagnostics);
  }

  @override
  Widget build(BuildContext context) {
    final nativeInfo = _nativeInfo;
    return Scaffold(
      appBar: AppBar(title: const Text('Aqli Edge')),
      body: AdaptiveWorkbench(
        sideSections: [
          RuntimeSection(
            platformVersion: _platformVersion,
            loadingRuntime: _loadingRuntime,
            profile: _profile,
            nativeInfo: nativeInfo,
            nativeHealth: _nativeHealth,
            delegates: _delegates,
            runningNativeSmokeTest: _smokingNativeRuntime,
            nativeSmokeTest: _lastNativeSmokeTest,
            nativeSmokeError: _nativeSmokeError,
            onRunNativeSmokeTest: _loadingRuntime || _smokingNativeRuntime
                ? null
                : () {
                    unawaited(_runNativeSmokeTest());
                  },
            onCopyRuntimeDiagnostics: _loadingRuntime
                ? null
                : () {
                    unawaited(_copyRuntimeDiagnostics());
                  },
            onRefreshRuntime: _loadingRuntime
                ? null
                : () {
                    unawaited(_loadRuntime(restoreDownloadedModel: false));
                  },
          ),
          _buildModelSection(),
        ],
        mainSections: [
          _buildChatSection(),
          ActivityLogSection(
            logs: _logs,
            onCopySupportBundle: () {
              unawaited(_copySupportBundle());
            },
            onPreviewSupportBundle: () {
              unawaited(_previewSupportBundle());
            },
            onSaveSupportBundle: () {
              unawaited(_saveSupportBundle());
            },
            onCopyLogs: () {
              unawaited(_copyActivityLog());
            },
            onClearLogs: _clearActivityLog,
          ),
        ],
      ),
    );
  }

  Future<void> _copyActivityLog() async {
    if (_logs.isEmpty) {
      return;
    }
    final copiedCount = _logs.length;
    final result = await copyTextToClipboard(
      text: exportActivityLogEntries(_logs, redactSecrets: true),
      successLogMessage: 'Redacted activity log copied ($copiedCount entries)',
      successFeedbackMessage: activityLogCopiedMessage(
        copiedCount,
        redacted: true,
      ),
      failureLogPrefix: 'Activity log copy failed',
      failureFeedbackMessage: activityLogCopyFailedMessage,
    );
    _reportClipboardAction(result);
  }

  Future<void> _copyRuntimeDiagnostics() async {
    final result = await copyTextToClipboard(
      text: redactDiagnosticText(_runtimeDiagnosticsText()),
      successLogMessage: runtimeDiagnosticsCopiedMessage,
      successFeedbackMessage: runtimeDiagnosticsCopiedMessage,
      failureLogPrefix: 'Runtime diagnostics copy failed',
      failureFeedbackMessage: runtimeDiagnosticsCopyFailedMessage,
    );
    _reportClipboardAction(result);
  }

  String _runtimeDiagnosticsText() {
    return exportRuntimeDiagnostics(
      platformVersion: _platformVersion,
      profile: _profile,
      nativeInfo: _nativeInfo,
      nativeHealth: _nativeHealth,
      delegates: _delegates,
      nativeSmokeDiagnostics: nativeSmokeDiagnosticsExportText(
        running: _smokingNativeRuntime,
        smoke: _lastNativeSmokeTest,
        error: _nativeSmokeError,
      ),
    );
  }

  Future<void> _copyModelDiagnostics() async {
    final result = await copyTextToClipboard(
      text: redactDiagnosticText(_modelDiagnosticsText()),
      successLogMessage: modelDiagnosticsCopiedMessage,
      successFeedbackMessage: modelDiagnosticsCopiedMessage,
      failureLogPrefix: 'Model diagnostics copy failed',
      failureFeedbackMessage: modelDiagnosticsCopyFailedMessage,
    );
    _reportClipboardAction(result);
  }

  Future<void> _copySupportBundle() async {
    await _copySupportBundleText(_supportBundleText());
  }

  Future<void> _copySupportBundleText(String bundleText) async {
    final result = await copySupportBundleToClipboard(bundleText);
    _reportSupportBundleAction(result);
  }

  Future<void> _previewSupportBundle() async {
    final bundleText = _supportBundleText();
    await showSupportBundlePreviewDialog(
      context: context,
      bundleText: bundleText,
      onCopy: () {
        unawaited(_copySupportBundleText(bundleText));
      },
      onCopySection: (title, sectionText) {
        unawaited(_copySupportBundleSectionText(title, sectionText));
      },
      onSave: () {
        unawaited(_saveSupportBundleText(bundleText));
      },
      onSaveSection: (title, sectionText) {
        unawaited(_saveSupportBundleSectionText(title, sectionText));
      },
    );
  }

  Future<void> _saveSupportBundle() async {
    await _saveSupportBundleText(_supportBundleText());
  }

  Future<void> _copySupportBundleSectionText(
    String title,
    String sectionText,
  ) async {
    final result = await copySupportBundleSectionToClipboard(
      title: title,
      sectionText: sectionText,
    );
    _reportSupportBundleAction(result);
  }

  Future<void> _saveSupportBundleText(String bundleText) async {
    final result = await saveSupportBundleToFile(bundleText);
    _reportSupportBundleAction(result);
  }

  Future<void> _saveSupportBundleSectionText(
    String title,
    String sectionText,
  ) async {
    final result = await saveSupportBundleSectionToFile(
      title: title,
      sectionText: sectionText,
    );
    _reportSupportBundleAction(result);
  }

  void _reportSupportBundleAction(SupportBundleActionResult result) {
    _log(result.logMessage);
    _showStatusSnackBar(result.feedbackMessage);
  }

  String _supportBundleText() {
    return exportSupportBundle(
      runtimeDiagnostics: _runtimeDiagnosticsText(),
      nativeSmokeDiagnostics: nativeSmokeDiagnosticsExportText(
        running: _smokingNativeRuntime,
        smoke: _lastNativeSmokeTest,
        error: _nativeSmokeError,
      ),
      modelDiagnostics: _modelDiagnosticsText(),
      mediaCacheDiagnostics: _mediaCacheDiagnosticsText(),
      chatDiagnostics: _chatDiagnosticsText(),
      logs: _logs,
      messages: _messages,
      runDiagnostics: _lastRunDiagnostics,
    );
  }

  String _mediaCacheDiagnosticsText() {
    return exportMediaCacheDiagnosticsSnapshot(
      MediaCacheDiagnosticsSnapshot(
        entries: [
          MediaCacheDiagnosticsEntry.sttAudio(
            path: _sttAudioPathState().path,
            cacheStatus: _sttAudioImportCacheStatus,
            canClean: _canCleanSttAudioImports,
            cleanup: _sttAudioImportCleanupTooltip,
            cleaning: _cleaningSttAudioImports,
          ),
          MediaCacheDiagnosticsEntry.visionImage(
            path: _visionImagePathState().path,
            cacheStatus: _visionImageImportCacheStatus,
            canClean: _canCleanVisionImageImports,
            cleanup: _visionImageImportCleanupTooltip,
            cleaning: _cleaningVisionImageImports,
          ),
          MediaCacheDiagnosticsEntry.ttsPlayback(
            path: _lastTtsPlaybackAudioPath ?? '',
            cacheStatus: _ttsPlaybackAudioCacheStatus,
            canClean: _canCleanTtsPlaybackAudioCache,
            cleanup: _ttsPlaybackAudioCleanupTooltip,
            cleaning: _cleaningTtsAudioOutputs,
          ),
        ],
      ),
    );
  }

  String _modelDiagnosticsText() {
    final selectedSavedModelEntry = _selectedSavedModelEntry();
    final modelAction = _currentModelActionState();
    final chatAction = _currentChatActionState();
    final runPreflightSummary = runPreflightStatusSummary(
      chatAction.runReadiness,
    );
    final runTarget = runTargetSummary(
      runMode: _runMode,
      selectedFormat: _selectedFormat,
      nativeMode: _currentNativeMode,
    );
    final savedCompatibility = selectedSavedModelEntry == null
        ? null
        : modelLibraryEntryCompatibilityLabel(selectedSavedModelEntry);

    return exportModelDiagnostics(
      modelSource: _modelSource,
      selectedFormat: _selectedFormat,
      modelLabel: _modelLabel,
      selectedModelPath: _modelPath,
      typedModelPath: _modelPathController.text,
      modelLifecycleSummary: modelAction.lifecycleSummary,
      modelPathReadiness: modelAction.modelPathReadiness,
      runTargetSummary: runTarget,
      runPreflightSummary: runPreflightSummary,
      modelLibraryStatus: _modelLibraryStatus,
      currentModelLibraryStatus: modelLibraryCurrentStatus(
        hasModelPath: modelAction.hasCurrentModelPath,
        selectedEntry: selectedSavedModelEntry,
      ),
      currentModelLibraryCompatibility: savedCompatibility,
      edgeModelDirectoryStatus: _edgeModelDirectoryStatus,
      edgeModelDirectoryScanStatus: _edgeModelDirectoryScanStatus,
      edgeModelDirectoryScanDetails: _edgeModelDirectoryScanDetails,
      edgeModelDirectoryScannedAt: aqliEdgeDirectoryScannedAtLabel(
        _edgeModelDirectoryScannedAt,
      ),
      localModelImportDetails: _selectedLocalModelImportDetails(
        selectedSavedModelEntry,
      ),
      localImportCacheStatus: _localImportCacheStatus,
      localImportStatus: _localImportStatus,
      remoteCacheStatus: _remoteCacheStatus,
      tokenizerImportStatus: _tokenizerImportStatus,
      downloadStatus: _downloadStatus,
      nativeFormatReadiness: _nativeFormatReadinessSummary(),
      nativeFormatNextStep: _nativeFormatNextStep(),
      hasCurrentModelPath: modelAction.hasCurrentModelPath,
      modelPathInAppSandbox: modelAction.modelPathInAppSandbox,
      hasPendingModelPathChange: modelAction.hasPendingModelPathChange,
      hasPendingModelPathClear: modelAction.hasPendingModelPathClear,
      probingModel: _probingModel,
      modelProbeSummary: _modelProbeSummary(),
      warmingModel: _warmingModel,
      warmModelStatus: _warmModelStatus,
      showAdapterDiagnostics: _adapterDiagnostics != null,
      adapterSummary: _adapterDiagnosticsSummary(),
      modelSegmentSummary: _modelSegmentSummary(),
      decodePlanSummary: _decodePlanSummary(),
      adapterChecksSummary: _adapterChecksSummary(),
      adapterNextStep: _adapterDiagnostics?.nextStep ?? '',
    );
  }

  Future<void> _copyChatDiagnostics() async {
    final result = await copyTextToClipboard(
      text: redactDiagnosticText(_chatDiagnosticsText()),
      successLogMessage: chatDiagnosticsCopiedMessage,
      successFeedbackMessage: chatDiagnosticsCopiedMessage,
      failureLogPrefix: 'Chat diagnostics copy failed',
      failureFeedbackMessage: chatDiagnosticsCopyFailedMessage,
    );
    _reportClipboardAction(result);
  }

  String _chatDiagnosticsText() {
    final chatAction = _currentChatActionState();
    return exportChatDiagnostics(
      runMode: _runMode,
      ttsOutputMode: _ttsOutputMode,
      maxGeneratedTokens: _maxGeneratedTokens,
      prompt: _promptController.text,
      voice: _voiceController.text,
      sttAudioPathState: chatAction.sttAudioPathState,
      visionImagePathState: chatAction.visionImagePathState,
      runReadiness: chatAction.runReadiness,
      running: _running,
      pickingSttAudio: _pickingSttAudio,
      pickingVisionImage: _pickingVisionImage,
      messageCount: _messages.length,
      runDiagnostics: _lastRunDiagnostics,
    );
  }

  void _clearActivityLog() {
    if (_logs.isEmpty) {
      return;
    }
    debugPrint('[aqli_edge_example] $activityLogClearedMessage');
    setState(_logs.clear);
    _showStatusSnackBar(activityLogClearedMessage);
  }

  void _showStatusSnackBar(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reportClipboardAction(ClipboardActionResult result) {
    _log(result.logMessage);
    _showStatusSnackBar(result.feedbackMessage);
  }

  ModelActionState _currentModelActionState() {
    return modelActionState(
      typedPath: _modelPathController.text,
      selectedModelPath: _modelPath,
      source: _modelSource,
      localImportRootPath: _localModelImportRootPath,
      probingModel: _probingModel,
      warmingModel: _warmingModel,
      modelProbeSummary: _modelProbeSummary(),
      warmModelStatus: _warmModelStatus,
      nativeFormatNextStep: _nativeFormatNextStep(),
      adapterNextStep: _adapterDiagnostics?.nextStep ?? '',
    );
  }

  Widget _buildModelSection() {
    final selectedSavedModelEntry = _selectedSavedModelEntry();
    final modelAction = _currentModelActionState();
    final chatAction = _currentChatActionState();
    final runPreflightSummary = runPreflightStatusSummary(
      chatAction.runReadiness,
    );
    final runTarget = runTargetSummary(
      runMode: _runMode,
      selectedFormat: _selectedFormat,
      nativeMode: _currentNativeMode,
    );
    final savedCompatibility = selectedSavedModelEntry == null
        ? null
        : modelLibraryEntryCompatibilityLabel(selectedSavedModelEntry);
    final latestPreferredSavedModelEntry = latestModelLibraryEntry(
      ModelLibrary(
        schemaVersion: modelLibrarySchemaVersion,
        entries: _modelLibraryEntries,
        updatedAt: DateTime.now().toUtc(),
      ),
      preferredFormat: _selectedFormat,
    );
    return ModelSection(
      modelSource: _modelSource,
      selectedFormat: _selectedFormat,
      hfRepositoryController: _hfRepositoryController,
      kaggleHandleController: _kaggleHandleController,
      kaggleFilePathController: _kaggleFilePathController,
      kaggleCredentialsController: _kaggleCredentialsController,
      downloadDirectoryController: _downloadDirectoryController,
      hfTokenController: _hfTokenController,
      modelPathController: _modelPathController,
      pickingModel: _pickingModel,
      pickingModelDirectory: _pickingModelDirectory,
      pickingTokenizer: _pickingTokenizer,
      pickingEdgeModelDirectory: _pickingEdgeModelDirectory,
      pickingDownloadDirectory: _pickingDownloadDirectory,
      importingLocalModel: _importingLocalModel,
      downloading: _downloading,
      probingModel: _probingModel,
      warmingModel: _warmingModel,
      downloadProgress: _downloadProgress,
      localImportStatus: _localImportStatus,
      tokenizerImportStatus: _tokenizerImportStatus,
      downloadStatus: _downloadStatus,
      remoteCacheStatus: _remoteCacheStatus,
      modelLibraryStatus: _modelLibraryStatus,
      currentModelLibraryCompatibility: savedCompatibility,
      edgeModelDirectoryStatus: _edgeModelDirectoryStatus,
      edgeModelDirectoryScanStatus: _edgeModelDirectoryScanStatus,
      edgeModelDirectoryScanDetails: _edgeModelDirectoryScanDetails,
      edgeModelDirectoryScannedAt: aqliEdgeDirectoryScannedAtLabel(
        _edgeModelDirectoryScannedAt,
      ),
      modelLabel: _modelLabel,
      modelLifecycleSummary: modelAction.lifecycleSummary,
      modelPathReadiness: modelAction.modelPathReadiness,
      runTargetSummary: runTarget,
      runPreflightSummary: runPreflightSummary,
      localModelImportDetails: _selectedLocalModelImportDetails(
        selectedSavedModelEntry,
      ),
      localImportCacheStatus: _localImportCacheStatus,
      hasSavedModel: _modelLibraryEntries.isNotEmpty,
      latestSavedModelLabel: latestPreferredSavedModelEntry?.label,
      savedModelEntries: _modelLibraryEntries,
      selectedSavedModelEntry: selectedSavedModelEntry,
      hasModelPath: modelAction.hasModelPath,
      hasCurrentModelPath: modelAction.hasCurrentModelPath,
      modelPathInAppSandbox: modelAction.modelPathInAppSandbox,
      hasPendingModelPathChange: modelAction.hasPendingModelPathChange,
      hasPendingModelPathClear: modelAction.hasPendingModelPathClear,
      nativeFormatReadiness: _nativeFormatReadinessSummary(),
      nativeFormatNextStep: _nativeFormatNextStep(),
      modelProbeSummary: _modelProbeSummary(),
      warmModelStatus: _warmModelStatus,
      directFfiCacheStatus: _directFfiCacheStatus(),
      showAdapterDiagnostics: _adapterDiagnostics != null,
      adapterSummary: _adapterDiagnosticsSummary(),
      modelSegmentSummary: _modelSegmentSummary(),
      decodePlanSummary: _decodePlanSummary(),
      adapterChecksSummary: _adapterChecksSummary(),
      adapterNextStep: _adapterDiagnostics?.nextStep ?? '',
      canReleaseWarmModel: _warmModelCacheKey != null || _warmingModel,
      onCopyModelDiagnostics: () {
        unawaited(_copyModelDiagnostics());
      },
      onUseLatestSavedModel: () {
        if (_logIfModelLifecycleBusy('Use latest saved model')) {
          return;
        }
        _useLatestSavedModel();
      },
      onUseSavedModel: (entry) {
        if (_logIfModelLifecycleBusy('Use saved model')) {
          return;
        }
        _useSavedModel(entry);
      },
      onForgetCurrentSavedModel: () {
        if (_logIfModelLifecycleBusy('Forget current saved model')) {
          return;
        }
        unawaited(_forgetCurrentSavedModel());
      },
      onCleanMissingSavedModels: () {
        if (_logIfModelLifecycleBusy('Clean missing saved models')) {
          return;
        }
        unawaited(_cleanMissingSavedModels());
      },
      onChooseEdgeModelDirectory: () {
        if (_logIfModelLifecycleBusy('Choose edge model directory')) {
          return;
        }
        unawaited(_chooseEdgeModelDirectory());
      },
      onResetEdgeModelDirectory: () {
        if (_logIfModelLifecycleBusy('Reset edge model directory')) {
          return;
        }
        unawaited(_resetEdgeModelDirectorySelection());
      },
      onSyncEdgeModelDirectory: () {
        if (_logIfModelLifecycleBusy('Sync edge model directory')) {
          return;
        }
        unawaited(_syncEdgeModelDirectoryFromAction());
      },
      onCleanLocalModelImports: () {
        if (_logIfModelLifecycleBusy('Clean local model imports')) {
          return;
        }
        unawaited(_cleanOrphanedLocalModelImports());
      },
      edgeModelDirectoryConfigured: _edgeModelDirectoryConfigured,
      edgeModelDirectoryResetAvailable: _edgeModelDirectoryResetAvailable,
      syncingEdgeModelDirectory: _syncingEdgeModelDirectory,
      edgeModelDirectoryTooltip: _edgeModelDirectoryTooltip,
      canCleanLocalModelImports: _canCleanLocalModelImports,
      localModelImportCleanupTooltip: _localModelImportCleanupTooltip,
      onCopyModelPath: () {
        unawaited(_copyModelPath());
      },
      onPasteModelPath: () {
        unawaited(_pasteModelPath());
      },
      onImportModelToSandbox: () {
        if (_logIfModelLifecycleBusy('Import model into app sandbox')) {
          return;
        }
        unawaited(_importSelectedModelToSandbox());
      },
      onModelSourceChanged: _handleModelSourceChanged,
      onFormatChanged: _handleModelFormatChanged,
      onChooseLocalModel: () {
        unawaited(_chooseLocalModel());
      },
      onChooseLocalModelDirectory: () {
        unawaited(_chooseLocalModelDirectory());
      },
      onChooseTokenizer: () {
        unawaited(_chooseTokenizerForSelectedModel());
      },
      onRepositoryChanged: _handleRepositoryChanged,
      onResetRepository: _resetHuggingFaceRepository,
      onKaggleHandleChanged: _handleKaggleHandleChanged,
      onResetKaggleHandle: _resetKaggleModelHandle,
      onDownloadDirectoryChanged: _applyTypedDownloadDirectory,
      onChooseDownloadDirectory: () {
        if (_logIfRemoteDownloadBusy('Choose download directory')) {
          return;
        }
        unawaited(_chooseDownloadDirectory(required: false));
      },
      onUseDefaultDownloadDirectory: () {
        if (_logIfRemoteDownloadBusy('Use default download directory')) {
          return;
        }
        unawaited(_useDefaultDownloadDirectory());
      },
      onUseCachedModel: () {
        if (_logIfRemoteDownloadBusy('Use cached model')) {
          return;
        }
        unawaited(_useCachedRemoteModel());
      },
      onRefreshCache: () {
        if (_logIfRemoteDownloadBusy('Refresh remote cache')) {
          return;
        }
        unawaited(_refreshRemoteCacheStatusFromUser());
      },
      onDownloadModel: () {
        if (_logIfRemoteDownloadBusy('Download model')) {
          return;
        }
        if (_modelSource == ModelSource.kaggle) {
          unawaited(_downloadKaggleModel());
        } else {
          unawaited(_downloadHuggingFaceModel());
        }
      },
      onModelPathChanged: _applyTypedModelPath,
      onApplyModelPath: () {
        if (_logIfModelLifecycleBusy('Apply model path')) {
          return;
        }
        unawaited(_applyTypedModelPathNow());
      },
      onProbeModel: () {
        if (_logIfModelLifecycleBusy('Check model')) {
          return;
        }
        unawaited(_probeSelectedModel());
      },
      onWarmModel: () {
        if (_logIfModelLifecycleBusy('Warm model')) {
          return;
        }
        unawaited(_warmSelectedModelCache());
      },
      onReleaseWarmModel: () {
        if (_logIfModelLifecycleBusy('Release warm model')) {
          return;
        }
        unawaited(_releaseNativeModelCache());
      },
      onClearModelPath: _clearModelPath,
    );
  }

  void _handleModelSourceChanged(ModelSource source) {
    setState(() {
      _modelSource = source;
      _clearModelReadinessCache();
    });
    _log('Model source changed: ${source.label}');
    if (source.isRemote) {
      unawaited(_restoreDownloadedModelAndRefreshCache());
    } else {
      unawaited(_refreshRemoteCacheStatus());
    }
  }

  void _handleModelFormatChanged(AqliEdgeModelFormat format) {
    final previousSavedModelEntry = _selectedSavedModelEntry();
    setState(() {
      _selectedFormat = format;
      _modelProbe = null;
      _adapterDiagnostics = null;
      _clearModelReadinessCache();
    });
    _log('Model format changed: ${format.value}');
    _logSelectedNativeReadiness();
    if (_selectEdgeDirectoryModelForFormatChange(
      format: format,
      previousSavedModelEntry: previousSavedModelEntry,
    )) {
      return;
    }
    if (_modelSource.isRemote) {
      unawaited(_restoreDownloadedModelAfterFormatChange());
    } else {
      unawaited(_probeSelectedModel());
    }
  }

  void _handleRepositoryChanged(String value) {
    _log(
      huggingFaceRepositoryChangeLogLine(
        input: value,
        fallback: defaultHuggingFaceModelId,
      ),
    );
    _scheduleRemoteCacheStatusRefresh();
  }

  void _resetHuggingFaceRepository() {
    setState(() {
      _hfRepositoryController.text = defaultHuggingFaceModelId;
    });
    _log('Repository reset to: $defaultHuggingFaceModelId');
    unawaited(_restoreDownloadedModelAndRefreshCache());
  }

  void _handleKaggleHandleChanged(String value) {
    _log(
      kaggleModelChangeLogLine(
        input: value,
        fallback: defaultKaggleModelHandle,
      ),
    );
    _scheduleRemoteCacheStatusRefresh();
  }

  void _resetKaggleModelHandle() {
    setState(() {
      _kaggleHandleController.text = defaultKaggleModelHandle;
      _kaggleFilePathController.clear();
    });
    _log('Kaggle model reset to: $defaultKaggleModelHandle');
    unawaited(_restoreDownloadedModelAndRefreshCache());
  }

  Future<void> _useDefaultDownloadDirectory() async {
    final dir = await _defaultRemoteTargetDirectory();
    _setDownloadDirectory(dir, status: defaultDownloadDirectoryStatus);
    _log(defaultDownloadDirectoryLogLine(dir));
    await _refreshRemoteCacheStatus();
  }

  Future<void> _useCachedRemoteModel() async {
    if (!_modelSource.isRemote) {
      return;
    }
    _log(remoteModelCacheSearchLogLine(_modelSource));
    final restored = await _restoreDownloadedModel();
    if (restored) {
      return;
    }
    await _refreshRemoteCacheStatus();
    if (!mounted) return;
    final miss = remoteModelCacheMissPresentation(
      source: _modelSource,
      sourceId: _currentRemoteSourceId,
      format: _selectedFormat,
    );
    setState(() {
      _downloadStatus = miss.status;
    });
    _log(miss.logLine);
  }

  Future<void> _refreshRemoteCacheStatusFromUser() async {
    if (!_modelSource.isRemote) {
      return;
    }
    _log(remoteModelCacheRefreshLogLine(_modelSource));
    await _refreshRemoteCacheStatus(scanFallback: true);
    if (!mounted) {
      return;
    }
    _log(remoteModelCacheStatusLogLine(_remoteCacheStatus));
  }

  void _clearModelPath() {
    _setModelPath(null, source: _modelSource);
    _log('Cleared model path');
  }

  Widget _buildChatSection() {
    final chatAction = _currentChatActionState();
    return ChatSection(
      runMode: _runMode,
      ttsOutputMode: _ttsOutputMode,
      maxGeneratedTokens: _maxGeneratedTokens,
      messages: _messages,
      runDiagnostics: _lastRunDiagnostics,
      chatScrollController: _chatScrollController,
      promptController: _promptController,
      voiceController: _voiceController,
      sttAudioPathController: _sttAudioPathController,
      sttAudioPathState: chatAction.sttAudioPathState,
      visionImagePathController: _visionImagePathController,
      visionImagePathState: chatAction.visionImagePathState,
      runReadiness: chatAction.runReadiness,
      running: _running,
      pickingSttAudio: _pickingSttAudio,
      pickingVisionImage: _pickingVisionImage,
      cleaningSttAudioImports: _cleaningSttAudioImports,
      cleaningVisionImageImports: _cleaningVisionImageImports,
      cleaningTtsAudioOutputs: _cleaningTtsAudioOutputs,
      sttAudioImportCacheStatus: _sttAudioImportCacheStatus,
      canCleanSttAudioImports: _canCleanSttAudioImports,
      sttAudioImportCleanupTooltip: _sttAudioImportCleanupTooltip,
      visionImageImportCacheStatus: _visionImageImportCacheStatus,
      canCleanVisionImageImports: _canCleanVisionImageImports,
      visionImageImportCleanupTooltip: _visionImageImportCleanupTooltip,
      ttsPlaybackAudioCacheStatus: _ttsPlaybackAudioCacheStatus,
      canCleanTtsAudioOutputs: _canCleanTtsPlaybackAudioCache,
      ttsPlaybackAudioCleanupTooltip: _ttsPlaybackAudioCleanupTooltip,
      onRunModeChanged: _handleRunModeChanged,
      onTtsOutputModeChanged: _handleTtsOutputModeChanged,
      onMaxGeneratedTokensChanged: _handleMaxGeneratedTokensChanged,
      onMaxGeneratedTokensChangeEnd: _handleMaxGeneratedTokensChangeEnd,
      onPickSttAudio: _chooseSttAudioFile,
      onClearSttAudio: _clearSttAudioFile,
      onCleanSttAudioImports: () {
        unawaited(_cleanSttAudioImportCache());
      },
      onPickVisionImage: _chooseVisionImageFile,
      onClearVisionImage: _clearVisionImageFile,
      onCleanVisionImageImports: () {
        unawaited(_cleanVisionImageImportCache());
      },
      onCleanTtsAudioOutputs: () {
        unawaited(_cleanTtsPlaybackAudioCache());
      },
      onCopyChatDiagnostics: () {
        unawaited(_copyChatDiagnostics());
      },
      onCopyChat: () {
        unawaited(_copyChatHistory());
      },
      onClearChat: _clearChatHistory,
      onRun: _runCurrentMode,
    );
  }

  Future<void> _copyChatHistory() async {
    if (_messages.isEmpty) {
      return;
    }
    final copiedCount = _messages.length;
    final result = await copyTextToClipboard(
      text: exportChatMessages(_messages, redactSecrets: true),
      successLogMessage: 'Redacted chat copied ($copiedCount messages)',
      successFeedbackMessage: chatHistoryCopiedMessage(
        copiedCount,
        redacted: true,
      ),
      failureLogPrefix: 'Chat copy failed',
      failureFeedbackMessage: chatHistoryCopyFailedMessage,
    );
    _reportClipboardAction(result);
  }

  void _clearChatHistory() {
    if (_messages.isEmpty) {
      return;
    }
    setState(() {
      _messages.clear();
      _lastRunDiagnostics = null;
    });
    _log('Chat cleared');
    _showStatusSnackBar('Chat cleared');
  }

  void _handleRunModeChanged(RunMode mode) {
    setState(() {
      _runMode = mode;
      _modelProbe = null;
      _adapterDiagnostics = null;
      _clearModelReadinessCache();
    });
    _log('Run mode changed: ${mode.label}');
    _logSelectedNativeReadiness();
    unawaited(_probeSelectedModel());
  }

  void _handleTtsOutputModeChanged(TtsOutputMode mode) {
    setState(() {
      _ttsOutputMode = mode;
    });
    _log('TTS output changed: ${mode.label}');
  }

  void _handleMaxGeneratedTokensChanged(int value) {
    setState(() {
      _maxGeneratedTokens = clampGeneratedTokens(value);
    });
  }

  void _handleMaxGeneratedTokensChangeEnd(int value) {
    final clampedValue = clampGeneratedTokens(value);
    if (_maxGeneratedTokens != clampedValue) {
      setState(() {
        _maxGeneratedTokens = clampedValue;
      });
    }
    _log(maxGeneratedTokensLogLine(clampedValue));
  }
}
