import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import '../models/model_file_helpers.dart' show preferredMobileModelExtensions;
import '../models/model_uri.dart' show defaultMemoryModelPath;
import 'status_messages.dart';

class ModelPathState {
  const ModelPathState({
    required this.path,
    required this.label,
    required this.format,
  });

  final String? path;
  final String? label;
  final AqliEdgeModelFormat format;
}

class NativeModelPathState {
  const NativeModelPathState({
    required this.inputPath,
    required this.resolvedPath,
    required this.importedPath,
    required this.source,
  });

  final String inputPath;
  final String resolvedPath;
  final String importedPath;
  final ModelSource source;

  bool get wasImportedForNative => importedPath != resolvedPath;
}

class NativeModelPathActionTarget {
  const NativeModelPathActionTarget({
    required this.explicitPath,
    required this.requestedPath,
  });

  final String? explicitPath;
  final String requestedPath;

  bool get usesDefaultMemoryModel => explicitPath == null;

  bool get requestsMemoryModel => isMemoryModelPath(requestedPath);
}

class SandboxModelImportAction {
  const SandboxModelImportAction._({
    required this.modelPath,
    required this.sourceOverride,
    required this.blockMessage,
  });

  const SandboxModelImportAction.ready({
    required String modelPath,
    required ModelSource? sourceOverride,
  }) : this._(
         modelPath: modelPath,
         sourceOverride: sourceOverride,
         blockMessage: null,
       );

  const SandboxModelImportAction.blocked(String message)
    : this._(modelPath: null, sourceOverride: null, blockMessage: message);

  final String? modelPath;
  final ModelSource? sourceOverride;
  final String? blockMessage;

  bool get canImport => modelPath != null;
}

const String modelFileAccessNotGrantedMessage =
    'model file access was not granted';
const String modelPathCopyUnavailableMessage = 'No model path selected';
const String modelPathCopyFailedMessage = 'Could not copy model path';
const String modelPathPasteUnavailableMessage = 'Clipboard has no model path';
const String modelPathPasteFailedMessage = 'Could not paste model path';
const String modelPathAlreadyAppliedMessage = 'No model path changes to apply';
const String modelPathClearPendingMessage =
    'Model path clear is already pending';
const String sandboxImportUnavailableMessage = 'No model path selected';
const String sandboxImportAlreadyReadyMessage =
    'Model is already in app sandbox';
const String sandboxImportFailedMessage =
    'Could not import model into app sandbox';

typedef NativeModelPathResolver = Future<String> Function(String path);

typedef NativeModelPathImporter =
    Future<String?> Function(
      String resolvedPath, {
      required ModelSource source,
      required String reason,
    });

String? normalizedModelPath(String? value) {
  final normalized = value?.trim() ?? '';
  return normalized.isEmpty ? null : normalized;
}

String? normalizedClipboardModelPath(String? value) {
  final normalized = normalizedModelPath(value);
  if (normalized == null) {
    return null;
  }
  return _extractedClipboardModelPath(normalized) ??
      _normalizedClipboardPathToken(normalized);
}

bool isLocalClipboardModelPath(String modelPath) {
  final normalized = normalizedModelPath(modelPath);
  if (normalized == null || isMemoryModelPath(normalized)) {
    return false;
  }
  return p.isAbsolute(normalized) ||
      normalized == '~' ||
      normalized.startsWith('~/') ||
      normalized.startsWith('./') ||
      normalized.startsWith('../') ||
      normalized.startsWith(r'.\') ||
      normalized.startsWith(r'..\') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(normalized);
}

String expandUserHomeModelPath(String modelPath, {String? homeDirectory}) {
  final normalized = normalizedModelPath(modelPath);
  if (normalized == null) {
    return modelPath;
  }
  final home = normalizedModelPath(homeDirectory);
  if (home == null || home == '~') {
    return normalized;
  }
  if (normalized == '~') {
    return home;
  }
  if (normalized.startsWith('~/')) {
    return p.join(home, normalized.substring(2));
  }
  return normalized;
}

String modelPathReadinessSummary({
  required String typedPath,
  required String? selectedModelPath,
  required ModelSource source,
  String? localImportRootPath,
  bool emptyTypedPathClearsSelected = false,
}) {
  final selected = normalizedModelPath(selectedModelPath);
  final typed = normalizedModelPath(typedPath);
  if (emptyTypedPathClearsSelected && typed == null && selected != null) {
    return 'Typed path pending clear: ${p.basename(selected)} will be cleared';
  }
  final path = selectedModelPathForAction(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  if (path == null) {
    return 'Choose, paste, download, or use a saved model';
  }
  final pendingTypedPath = typed != null && typed != selected;
  final prefix = pendingTypedPath
      ? 'Typed path pending apply'
      : 'Selected path';
  if (isMemoryModelPath(path)) {
    return '$prefix: memory demo model';
  }
  final label = p.basename(path);
  final format = AqliEdgeModelFormat.fromPath(path)?.value ?? 'format pending';
  if (isModelPathInAppSandbox(
    modelPath: path,
    localImportRootPath: localImportRootPath,
  )) {
    return '$prefix: $label ($format); ready in app sandbox';
  }
  if (shouldImportExternalModelPath(path)) {
    return '$prefix: $label ($format); Import sandbox copies for file access';
  }
  if (source == ModelSource.local ||
      (pendingTypedPath && isLocalClipboardModelPath(path))) {
    return '$prefix: $label ($format); Import sandbox resolves local model and sidecars';
  }
  return '$prefix: $label ($format); remote cache artifact';
}

bool isModelPathInAppSandbox({
  required String modelPath,
  required String? localImportRootPath,
}) {
  final path = normalizedModelPath(modelPath);
  final root = normalizedModelPath(localImportRootPath);
  if (path == null || root == null || isMemoryModelPath(path)) {
    return false;
  }
  final normalizedPath = p.normalize(path);
  final normalizedRoot = p.normalize(root);
  return p.equals(normalizedRoot, normalizedPath) ||
      p.isWithin(normalizedRoot, normalizedPath);
}

bool selectedModelPathInAppSandbox({
  required String typedPath,
  required String? selectedModelPath,
  required String? localImportRootPath,
}) {
  final path = selectedModelPathForAction(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  if (path == null) {
    return false;
  }
  return isModelPathInAppSandbox(
    modelPath: path,
    localImportRootPath: localImportRootPath,
  );
}

bool selectedModelPathNeedsSandboxImport({
  required String typedPath,
  required String? selectedModelPath,
  required ModelSource source,
  required String? localImportRootPath,
}) {
  final selected = normalizedModelPath(selectedModelPath);
  final typed = normalizedModelPath(typedPath);
  final path = typed ?? selected;
  if (path == null || isMemoryModelPath(path)) {
    return false;
  }
  if (isModelPathInAppSandbox(
    modelPath: path,
    localImportRootPath: localImportRootPath,
  )) {
    return false;
  }
  final pendingTypedPath = typed != null && typed != selected;
  return shouldImportExternalModelPath(path) ||
      source == ModelSource.local ||
      (pendingTypedPath && isLocalClipboardModelPath(path));
}

SandboxModelImportAction sandboxModelImportAction({
  required String typedPath,
  required String? selectedModelPath,
  required ModelSource currentSource,
  required String? localImportRootPath,
}) {
  if (hasPendingModelPathClear(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  )) {
    return const SandboxModelImportAction.blocked(modelPathClearPendingMessage);
  }

  final modelPath = selectedModelPathForAction(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  if (modelPath == null) {
    return const SandboxModelImportAction.blocked(
      sandboxImportUnavailableMessage,
    );
  }
  if (isModelPathInAppSandbox(
    modelPath: modelPath,
    localImportRootPath: localImportRootPath,
  )) {
    return const SandboxModelImportAction.blocked(
      sandboxImportAlreadyReadyMessage,
    );
  }

  return SandboxModelImportAction.ready(
    modelPath: modelPath,
    sourceOverride: sourceOverrideForPendingTypedModelPath(
      typedPath: typedPath,
      selectedModelPath: selectedModelPath,
      currentSource: currentSource,
    ),
  );
}

ModelSource? sourceOverrideForPendingTypedModelPath({
  required String typedPath,
  required String? selectedModelPath,
  required ModelSource currentSource,
}) {
  final typed = normalizedModelPath(typedPath);
  if (typed == null || typed == normalizedModelPath(selectedModelPath)) {
    return null;
  }
  return sourceForPastedModelPath(
    currentSource: currentSource,
    modelPath: typed,
  );
}

ModelSource sourceForPastedModelPath({
  required ModelSource currentSource,
  required String modelPath,
}) {
  return isLocalClipboardModelPath(modelPath)
      ? ModelSource.local
      : currentSource;
}

ModelSource sourceForModelPathInput({
  required ModelSource currentSource,
  required String modelPath,
}) {
  return sourceForPastedModelPath(
    currentSource: currentSource,
    modelPath: modelPath,
  );
}

String? _extractedClipboardModelPath(String value) {
  for (final candidate in _clipboardModelPathCandidates(value)) {
    final normalized = _normalizedClipboardPathToken(candidate);
    if (normalized != null && _isLikelyClipboardModelPath(normalized)) {
      return normalized;
    }
  }
  return null;
}

Iterable<String> _clipboardModelPathCandidates(String value) sync* {
  yield value;
  for (final line in value.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      continue;
    }
    yield trimmed;
    yield* _quotedClipboardSegments(trimmed);
    yield* _flaggedClipboardSegments(trimmed);
    yield* _tailClipboardSegments(trimmed);
    yield* _pathSegmentsEndingWithModelExtension(trimmed);
  }
}

Iterable<String> _quotedClipboardSegments(String value) sync* {
  final quoted = RegExp(r'''["']([^"']+)["']''');
  for (final match in quoted.allMatches(value)) {
    final segment = match.group(1);
    if (segment != null) {
      yield segment;
    }
  }
}

Iterable<String> _flaggedClipboardSegments(String value) sync* {
  final patterns = [
    RegExp(r'''--model(?:=|\s+)(?:"([^"]+)"|'([^']+)'|((?:\\.|[^\s])+))'''),
    RegExp(r'''(?:^|\s)model=(?:"([^"]+)"|'([^']+)'|((?:\\.|[^\s])+))'''),
  ];
  for (final pattern in patterns) {
    for (final match in pattern.allMatches(value)) {
      yield _firstMatchedGroup(match, 1, 2, 3);
    }
  }
}

Iterable<String> _tailClipboardSegments(String value) sync* {
  const separators = [': ', '= ', ' -> '];
  for (final separator in separators) {
    final index = value.lastIndexOf(separator);
    if (index >= 0 && index + separator.length < value.length) {
      yield value.substring(index + separator.length);
    }
  }
}

Iterable<String> _pathSegmentsEndingWithModelExtension(String value) sync* {
  final lower = value.toLowerCase();
  for (final extension in preferredMobileModelExtensions) {
    var start = 0;
    while (start < lower.length) {
      final extensionStart = lower.indexOf(extension, start);
      if (extensionStart < 0) {
        break;
      }
      final pathStart = _pathPrefixStartBefore(value, extensionStart);
      if (pathStart != null) {
        yield value.substring(pathStart, extensionStart + extension.length);
      }
      start = extensionStart + extension.length;
    }
  }
}

int? _pathPrefixStartBefore(String value, int before) {
  final search = value.substring(0, before + 1);
  final prefixes = [
    RegExp(r'file://'),
    RegExp(r'[A-Za-z]:[\\/]'),
    RegExp(r'~[\\/]'),
    RegExp(r'\.\.?[\\/]'),
    RegExp(r'/'),
  ];
  int? best;
  for (final prefix in prefixes) {
    for (final match in prefix.allMatches(search)) {
      if (_isPathStartBoundary(value, match.start)) {
        best = match.start;
      }
    }
  }
  return best;
}

bool _isPathStartBoundary(String value, int index) {
  if (index == 0) {
    return true;
  }
  final previous = value[index - 1];
  return previous.trim().isEmpty ||
      previous == '"' ||
      previous == "'" ||
      previous == '(' ||
      previous == '[' ||
      previous == '{' ||
      previous == '<' ||
      previous == '=';
}

String _firstMatchedGroup(RegExpMatch match, int first, int second, int third) {
  return match.group(first) ?? match.group(second) ?? match.group(third) ?? '';
}

String? _normalizedClipboardPathToken(String value) {
  var normalized = normalizedModelPath(value);
  if (normalized == null) {
    return null;
  }
  normalized = _stripTrailingClipboardPunctuation(normalized);
  if (normalized.length >= 2) {
    final first = normalized[0];
    final last = normalized[normalized.length - 1];
    if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
      normalized = normalized.substring(1, normalized.length - 1).trim();
    }
  }
  if (normalized.startsWith('file://')) {
    try {
      normalized = Uri.parse(normalized).toFilePath();
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    }
  }
  normalized = _unescapePosixShellPath(normalized);
  return normalizedModelPath(normalized);
}

String _unescapePosixShellPath(String value) {
  if (RegExp(r'^[A-Za-z]:[\\/]').hasMatch(value)) {
    return value;
  }
  return value.replaceAllMapped(
    RegExp(r'''\\([\s"'()[\]{}<>;&|\\])'''),
    (match) => match.group(1)!,
  );
}

String _stripTrailingClipboardPunctuation(String value) {
  var trimmed = value.trim();
  while (trimmed.isNotEmpty &&
      (trimmed.endsWith(',') ||
          trimmed.endsWith(';') ||
          trimmed.endsWith(')') ||
          trimmed.endsWith(']') ||
          trimmed.endsWith('}') ||
          trimmed.endsWith('>'))) {
    trimmed = trimmed.substring(0, trimmed.length - 1).trimRight();
  }
  return trimmed;
}

bool _isLikelyClipboardModelPath(String value) {
  if (isMemoryModelPath(value) || isLocalClipboardModelPath(value)) {
    return true;
  }
  if (AqliEdgeModelFormat.fromPath(value) == null) {
    return false;
  }
  return !RegExp(r'\s').hasMatch(value);
}

String? selectedModelPathForAction({
  required String typedPath,
  required String? selectedModelPath,
}) {
  return normalizedModelPath(typedPath) ??
      normalizedModelPath(selectedModelPath);
}

String selectedModelPathOrDefault({
  required String typedPath,
  required String? selectedModelPath,
}) {
  return selectedModelPathForAction(
        typedPath: typedPath,
        selectedModelPath: selectedModelPath,
      ) ??
      defaultMemoryModelPath;
}

NativeModelPathActionTarget nativeModelPathActionTarget({
  required String typedPath,
  required String? selectedModelPath,
}) {
  final explicitPath = selectedModelPathForAction(
    typedPath: typedPath,
    selectedModelPath: selectedModelPath,
  );
  return NativeModelPathActionTarget(
    explicitPath: explicitPath,
    requestedPath: explicitPath ?? defaultMemoryModelPath,
  );
}

bool hasSelectedModelPathForAction({
  required String typedPath,
  required String? selectedModelPath,
}) {
  return selectedModelPathForAction(
        typedPath: typedPath,
        selectedModelPath: selectedModelPath,
      ) !=
      null;
}

bool hasPendingModelPathChange({
  required String typedPath,
  required String? selectedModelPath,
}) {
  return normalizedModelPath(typedPath) !=
      normalizedModelPath(selectedModelPath);
}

bool hasPendingModelPathClear({
  required String typedPath,
  required String? selectedModelPath,
}) {
  return normalizedModelPath(typedPath) == null &&
      normalizedModelPath(selectedModelPath) != null;
}

String modelPathCopiedMessage(String modelPath) {
  return 'Model path copied: ${p.basename(modelPath.trim())}';
}

String modelPathPastedMessage(String modelPath) {
  return 'Model path pasted: ${p.basename(modelPath.trim())}';
}

ModelPathState modelPathStateForValue(
  String? value, {
  required AqliEdgeModelFormat fallbackFormat,
}) {
  final path = normalizedModelPath(value);
  return ModelPathState(
    path: path,
    label: path == null ? null : p.basename(path),
    format: path == null
        ? fallbackFormat
        : AqliEdgeModelFormat.fromPath(path) ?? fallbackFormat,
  );
}

ModelSource sourceForResolvedModelPath({
  required ModelSource currentSource,
  required String resolvedPath,
}) {
  if (currentSource == ModelSource.local ||
      shouldImportExternalModelPath(resolvedPath)) {
    return ModelSource.local;
  }
  return currentSource;
}

bool shouldImportResolvedModelForNative({
  required ModelSource source,
  required String resolvedPath,
}) {
  if (isMemoryModelPath(resolvedPath)) {
    return false;
  }
  return source == ModelSource.local ||
      shouldImportExternalModelPath(resolvedPath);
}

NativeModelPathState nativeModelPathState({
  required String inputPath,
  required String resolvedPath,
  required String importedPath,
  required ModelSource resolvedSource,
}) {
  return NativeModelPathState(
    inputPath: inputPath,
    resolvedPath: resolvedPath,
    importedPath: importedPath,
    source: importedPath == resolvedPath ? resolvedSource : ModelSource.local,
  );
}

List<String> localModelFolderLogLines(NativeModelPathState state) {
  if (state.resolvedPath == state.inputPath) {
    return ['Selected local model folder: ${state.inputPath}'];
  }
  return ['Resolved model folder to primary file: ${state.resolvedPath}'];
}

List<String> localModelFileLogLines(NativeModelPathState state) {
  return ['Selected local model: ${state.inputPath}'];
}

List<String> typedModelPathLogLines(NativeModelPathState state) {
  return [
    if (state.wasImportedForNative)
      'Typed model path imported for native runtime: ${state.importedPath}',
    if (state.resolvedPath == state.inputPath)
      'Applied typed model path: ${state.inputPath}'
    else
      'Resolved typed model path to: ${state.resolvedPath}',
  ];
}

List<String> sandboxImportLogLines(NativeModelPathState state) {
  return [
    if (state.resolvedPath != state.inputPath)
      'Resolved sandbox import path to: ${state.resolvedPath}',
    if (state.wasImportedForNative)
      'Imported model into app sandbox: ${state.importedPath}'
    else
      'Model already ready for app sandbox: ${state.importedPath}',
  ];
}

String sandboxImportResultMessage(NativeModelPathState state) {
  final label = p.basename(state.importedPath);
  return state.wasImportedForNative
      ? 'Imported sandbox model: $label'
      : 'Model ready: $label';
}

bool shouldPromoteNativeModelPathSelection({
  required String? selectedModelPath,
  required NativeModelPathState state,
}) {
  final selected = normalizedModelPath(selectedModelPath);
  final imported = normalizedModelPath(state.importedPath);
  if (selected == null || imported == null || isMemoryModelPath(imported)) {
    return false;
  }
  return selected != imported;
}

String nativeModelPathPromotedLogLine(
  NativeModelPathState state, {
  required String reason,
}) {
  final label = state.wasImportedForNative ? 'sandbox model' : 'resolved model';
  return 'Using $label for $reason: ${state.importedPath}';
}

NativeModelPathState requireNativeModelPathState(NativeModelPathState? state) {
  if (state == null) {
    throw StateError(modelFileAccessNotGrantedMessage);
  }
  return state;
}

Future<NativeModelPathState?> resolveNativeModelPathForAction({
  required String path,
  required String reason,
  required ModelSource currentSource,
  ModelSource? sourceOverride,
  required NativeModelPathResolver resolvePath,
  required NativeModelPathImporter importPath,
}) async {
  final resolved = await resolvePath(path);
  final source =
      sourceOverride ??
      sourceForResolvedModelPath(
        currentSource: currentSource,
        resolvedPath: resolved,
      );
  final imported = await importPath(resolved, source: source, reason: reason);
  if (imported == null) {
    return null;
  }
  return nativeModelPathState(
    inputPath: path,
    resolvedPath: resolved,
    importedPath: imported,
    resolvedSource: source,
  );
}
