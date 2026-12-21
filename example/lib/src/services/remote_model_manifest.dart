import 'dart:convert';
import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/model_file_helpers.dart';

const String remoteModelManifestFilename = 'aqli_edge_model_manifest.json';

class RemoteModelManifest {
  const RemoteModelManifest({
    required this.schemaVersion,
    required this.provider,
    required this.sourceId,
    required this.format,
    required this.selectedArtifact,
    required this.artifacts,
    this.artifactFingerprints = const {},
    required this.createdAt,
  });

  final int schemaVersion;
  final String provider;
  final String sourceId;
  final AqliEdgeModelFormat format;
  final String selectedArtifact;
  final List<String> artifacts;
  final Map<String, String> artifactFingerprints;
  final DateTime createdAt;

  factory RemoteModelManifest.fromJson(Map<String, Object?> json) {
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != 1) {
      throw const FormatException('unsupported remote model manifest schema');
    }

    final selectedArtifact = _safeManifestRelativePath(
      _requiredString(json, 'selectedArtifact'),
    );
    final rawArtifacts = json['artifacts'];
    if (rawArtifacts is! List) {
      throw const FormatException(
        'remote model manifest artifacts must be a list',
      );
    }
    final artifacts = rawArtifacts
        .map(
          (artifact) => _safeManifestRelativePath(
            _requiredStringValue(artifact, 'artifact'),
          ),
        )
        .toList();
    final artifactFingerprints = _parseArtifactFingerprints(
      json['artifactFingerprints'],
    );

    return RemoteModelManifest(
      schemaVersion: schemaVersion,
      provider: _requiredString(json, 'provider'),
      sourceId: _requiredString(json, 'sourceId'),
      format: _parseManifestFormat(_requiredString(json, 'format')),
      selectedArtifact: selectedArtifact,
      artifacts: artifacts,
      artifactFingerprints: artifactFingerprints,
      createdAt: _parseManifestTimestamp(_requiredString(json, 'createdAt')),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'provider': provider,
      'sourceId': sourceId,
      'format': format.value,
      'selectedArtifact': selectedArtifact,
      'artifacts': artifacts,
      if (artifactFingerprints.isNotEmpty)
        'artifactFingerprints': artifactFingerprints,
      'createdAt': createdAt.toUtc().toIso8601String(),
    };
  }
}

class RemoteModelManifestWriteResult {
  const RemoteModelManifestWriteResult({
    required this.file,
    required this.manifest,
  });

  final File file;
  final RemoteModelManifest manifest;
}

class RemoteModelManifestReadResult {
  const RemoteModelManifestReadResult({
    required this.file,
    required this.manifest,
  });

  final File file;
  final RemoteModelManifest manifest;
}

class RemoteModelCacheInspection {
  const RemoteModelCacheInspection({
    required this.summary,
    required this.canRestore,
    this.restoreFile,
  });

  final String summary;
  final bool canRestore;
  final File? restoreFile;
}

class RemoteModelCacheRestoreResult {
  const RemoteModelCacheRestoreResult({
    required this.modelFile,
    required this.fromManifest,
    this.promotedManifest,
    this.promotionError,
  });

  final File modelFile;
  final bool fromManifest;
  final RemoteModelManifestWriteResult? promotedManifest;
  final Object? promotionError;
}

class RemoteModelCacheRestorePresentation {
  const RemoteModelCacheRestorePresentation({
    required this.modelFile,
    required this.status,
    required this.logLines,
  });

  final File modelFile;
  final String status;
  final List<String> logLines;
}

Future<RemoteModelManifestWriteResult> writeRemoteModelManifest({
  required Directory rootDir,
  required File selectedModel,
  required String provider,
  required String sourceId,
  required AqliEdgeModelFormat format,
  DateTime? createdAt,
}) async {
  await rootDir.create(recursive: true);
  final selectedArtifact = _safeRelativePath(
    selectedModel.path,
    rootDir: rootDir.path,
  );
  final artifacts = await listRemoteModelManifestArtifacts(rootDir);
  final manifestArtifacts =
      (artifacts.contains(selectedArtifact)
              ? artifacts
              : [selectedArtifact, ...artifacts])
          .toList()
        ..sort(compareRepositoryFiles);
  final artifactFingerprints = await remoteModelManifestArtifactFingerprints(
    rootDir: rootDir,
    artifacts: manifestArtifacts,
  );
  final manifest = RemoteModelManifest(
    schemaVersion: 1,
    provider: provider,
    sourceId: sourceId,
    format: format,
    selectedArtifact: selectedArtifact,
    artifacts: manifestArtifacts,
    artifactFingerprints: artifactFingerprints,
    createdAt: createdAt ?? DateTime.now().toUtc(),
  );
  final file = File(p.join(rootDir.path, remoteModelManifestFilename));
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(manifest.toJson())}\n',
  );
  return RemoteModelManifestWriteResult(file: file, manifest: manifest);
}

Future<RemoteModelManifestReadResult?> readRemoteModelManifest(
  Directory rootDir,
) async {
  final file = File(p.join(rootDir.path, remoteModelManifestFilename));
  if (!await file.exists()) {
    return null;
  }
  final decoded = jsonDecode(await file.readAsString());
  if (decoded is! Map) {
    throw const FormatException('remote model manifest must be a JSON object');
  }
  return RemoteModelManifestReadResult(
    file: file,
    manifest: RemoteModelManifest.fromJson(Map<String, Object?>.from(decoded)),
  );
}

Future<File?> selectedRemoteModelManifestArtifact({
  required Directory rootDir,
  required String provider,
  required String sourceId,
  required AqliEdgeModelFormat format,
}) async {
  try {
    final result = await readRemoteModelManifest(rootDir);
    if (result == null) {
      return null;
    }
    final manifest = result.manifest;
    if (manifest.provider != provider ||
        manifest.sourceId != sourceId ||
        manifest.format != format) {
      return null;
    }
    if (!isMobileRepositoryModelFile(
      manifest.selectedArtifact,
      preferredExtensions: mobileModelExtensionsForFormat(format),
    )) {
      return null;
    }
    final selected = _manifestArtifactFile(
      rootDir: rootDir,
      relativePath: manifest.selectedArtifact,
    );
    if (!await selected.exists()) {
      return null;
    }
    if (!await _manifestArtifactFingerprintMatches(
      rootDir: rootDir,
      manifest: manifest,
      relativePath: manifest.selectedArtifact,
    )) {
      return null;
    }
    return selected;
  } catch (_) {
    return null;
  }
}

Future<RemoteModelCacheRestoreResult?> restoreRemoteModelCache({
  required Directory rootDir,
  required String provider,
  required String sourceId,
  required AqliEdgeModelFormat format,
  bool promoteScanResult = true,
}) async {
  if (!await rootDir.exists()) {
    return null;
  }

  final manifestModel = await selectedRemoteModelManifestArtifact(
    rootDir: rootDir,
    provider: provider,
    sourceId: sourceId,
    format: format,
  );
  if (manifestModel != null) {
    return RemoteModelCacheRestoreResult(
      modelFile: manifestModel,
      fromManifest: true,
    );
  }

  final primary = await findPrimaryMobileModelFile(
    rootDir,
    preferredExtensions: mobileModelExtensionsForFormat(format),
  );
  if (primary == null) {
    return null;
  }

  RemoteModelManifestWriteResult? promotedManifest;
  Object? promotionError;
  if (promoteScanResult) {
    try {
      promotedManifest = await writeRemoteModelManifest(
        rootDir: rootDir,
        selectedModel: primary,
        provider: provider,
        sourceId: sourceId,
        format: format,
      );
    } catch (error) {
      promotionError = error;
    }
  }

  return RemoteModelCacheRestoreResult(
    modelFile: primary,
    fromManifest: false,
    promotedManifest: promotedManifest,
    promotionError: promotionError,
  );
}

Future<RemoteModelCacheInspection> inspectRemoteModelCache({
  required Directory rootDir,
  required String provider,
  required String sourceId,
  required AqliEdgeModelFormat format,
  bool scanFallback = true,
}) async {
  if (!await rootDir.exists()) {
    return const RemoteModelCacheInspection(
      summary: 'No cache directory',
      canRestore: false,
    );
  }

  var note = 'manifest missing';
  try {
    final result = await readRemoteModelManifest(rootDir);
    if (result != null) {
      final manifest = result.manifest;
      note =
          _manifestMismatchReason(
            manifest: manifest,
            provider: provider,
            sourceId: sourceId,
            format: format,
          ) ??
          'manifest selected artifact unavailable';
      if (note == 'manifest selected artifact unavailable') {
        final selected = _manifestArtifactFile(
          rootDir: rootDir,
          relativePath: manifest.selectedArtifact,
        );
        if (!isMobileRepositoryModelFile(
          manifest.selectedArtifact,
          preferredExtensions: mobileModelExtensionsForFormat(format),
        )) {
          note = 'manifest selected artifact is not a ${format.value} model';
        } else if (!await selected.exists()) {
          note = 'manifest artifact missing: ${manifest.selectedArtifact}';
        } else if (!await _manifestArtifactFingerprintMatches(
          rootDir: rootDir,
          manifest: manifest,
          relativePath: manifest.selectedArtifact,
        )) {
          note = 'manifest artifact changed: ${manifest.selectedArtifact}';
        } else {
          return RemoteModelCacheInspection(
            summary:
                'Ready from manifest: ${_relativeCachePath(rootDir, selected)}',
            canRestore: true,
            restoreFile: selected,
          );
        }
      }
    }
  } catch (_) {
    note = 'manifest unreadable';
  }

  if (!scanFallback) {
    return RemoteModelCacheInspection(
      summary: note == 'manifest missing'
          ? 'No manifest cache'
          : 'Cache manifest not reusable ($note)',
      canRestore: false,
    );
  }

  final fallback = await findPrimaryMobileModelFile(
    rootDir,
    preferredExtensions: mobileModelExtensionsForFormat(format),
  );
  if (fallback != null) {
    return RemoteModelCacheInspection(
      summary:
          'Scan fallback: ${_relativeCachePath(rootDir, fallback)} ($note)',
      canRestore: true,
      restoreFile: fallback,
    );
  }

  return RemoteModelCacheInspection(
    summary: 'No ${format.value} cache ($note)',
    canRestore: false,
  );
}

Future<List<String>> listRemoteModelManifestArtifacts(Directory rootDir) async {
  if (!await rootDir.exists()) {
    return const [];
  }
  final artifacts = <String>[];
  await for (final entity in rootDir.list(recursive: true)) {
    if (entity is! File) {
      continue;
    }
    final relative = _safeRelativePath(entity.path, rootDir: rootDir.path);
    if (relative == remoteModelManifestFilename) {
      continue;
    }
    if (isMobileRepositoryArtifact(relative)) {
      artifacts.add(relative);
    }
  }
  artifacts.sort(compareRepositoryFiles);
  return artifacts;
}

Future<Map<String, String>> remoteModelManifestArtifactFingerprints({
  required Directory rootDir,
  required Iterable<String> artifacts,
}) async {
  final fingerprints = <String, String>{};
  for (final artifact in artifacts) {
    final relative = _safeManifestRelativePath(artifact);
    final fingerprint = await _manifestArtifactFingerprint(
      _manifestArtifactFile(rootDir: rootDir, relativePath: relative),
    );
    if (fingerprint != null) {
      fingerprints[relative] = fingerprint;
    }
  }
  return fingerprints;
}

String remoteModelManifestLogLine(RemoteModelManifestWriteResult result) {
  return 'Model manifest written: ${result.file.path}';
}

String remoteModelManifestRestoreLogLine(File selectedModel) {
  return 'Restored downloaded model from manifest: ${selectedModel.path}';
}

String remoteModelCacheRestoreStatus(RemoteModelCacheRestoreResult result) {
  return result.fromManifest
      ? 'Ready from manifest: ${p.basename(result.modelFile.path)}'
      : 'Restored by scan: ${p.basename(result.modelFile.path)}';
}

String remoteModelCacheRestoreLogLine(RemoteModelCacheRestoreResult result) {
  return result.fromManifest
      ? remoteModelManifestRestoreLogLine(result.modelFile)
      : 'Restored downloaded model: ${result.modelFile.path}';
}

RemoteModelCacheRestorePresentation remoteModelCacheRestorePresentation(
  RemoteModelCacheRestoreResult result,
) {
  return RemoteModelCacheRestorePresentation(
    modelFile: result.modelFile,
    status: remoteModelCacheRestoreStatus(result),
    logLines: [
      if (result.promotedManifest != null)
        remoteModelManifestLogLine(result.promotedManifest!),
      if (result.promotionError != null)
        'Model manifest write skipped: ${result.promotionError}',
      remoteModelCacheRestoreLogLine(result),
    ],
  );
}

File _manifestArtifactFile({
  required Directory rootDir,
  required String relativePath,
}) {
  final relative = _safeManifestRelativePath(relativePath);
  final normalizedRoot = p.normalize(rootDir.path);
  final normalizedPath = p.normalize(p.join(normalizedRoot, relative));
  if (!p.isWithin(normalizedRoot, normalizedPath)) {
    throw StateError('manifest artifact is outside the model directory');
  }
  return File(normalizedPath);
}

String _relativeCachePath(Directory rootDir, File file) {
  try {
    return _safeRelativePath(file.path, rootDir: rootDir.path);
  } catch (_) {
    return p.basename(file.path);
  }
}

Future<bool> _manifestArtifactFingerprintMatches({
  required Directory rootDir,
  required RemoteModelManifest manifest,
  required String relativePath,
}) async {
  final expected = manifest.artifactFingerprints[relativePath];
  if (expected == null || expected.isEmpty) {
    return true;
  }
  final actual = await _manifestArtifactFingerprint(
    _manifestArtifactFile(rootDir: rootDir, relativePath: relativePath),
  );
  return actual == expected;
}

Future<void> _writeTextFileAtomically(File file, String content) async {
  final partial = File('${file.path}.part');
  if (await partial.exists()) {
    await partial.delete();
  }
  try {
    await partial.writeAsString(content, flush: true);
    try {
      await partial.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) {
        await file.delete();
      }
      await partial.rename(file.path);
    }
  } catch (_) {
    if (await partial.exists()) {
      await partial.delete();
    }
    rethrow;
  }
}

Future<String?> _manifestArtifactFingerprint(File file) async {
  try {
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) {
      return null;
    }
    return '${stat.size}:${stat.modified.microsecondsSinceEpoch}';
  } catch (_) {
    return null;
  }
}

String _safeRelativePath(String path, {required String rootDir}) {
  final normalizedRoot = p.normalize(rootDir);
  final normalizedPath = p.normalize(path);
  if (!p.equals(normalizedRoot, normalizedPath) &&
      !p.isWithin(normalizedRoot, normalizedPath)) {
    throw StateError('manifest artifact is outside the model directory');
  }
  final relative = p.relative(normalizedPath, from: normalizedRoot);
  if (!isSafeRelativePath(relative)) {
    throw StateError('manifest artifact path is not safe');
  }
  return relative;
}

String? _manifestMismatchReason({
  required RemoteModelManifest manifest,
  required String provider,
  required String sourceId,
  required AqliEdgeModelFormat format,
}) {
  if (manifest.provider != provider) {
    return 'manifest provider is ${manifest.provider}';
  }
  if (manifest.sourceId != sourceId) {
    return 'manifest source differs';
  }
  if (manifest.format != format) {
    return 'manifest format is ${manifest.format.value}';
  }
  return null;
}

Map<String, String> _parseArtifactFingerprints(Object? value) {
  if (value == null) {
    return const {};
  }
  if (value is! Map) {
    throw const FormatException(
      'remote model manifest artifactFingerprints must be an object',
    );
  }
  final fingerprints = <String, String>{};
  value.forEach((key, fingerprint) {
    if (key is! String || fingerprint is! String || fingerprint.isEmpty) {
      throw const FormatException(
        'remote model manifest artifact fingerprints must be strings',
      );
    }
    fingerprints[_safeManifestRelativePath(key)] = fingerprint;
  });
  return fingerprints;
}

String _safeManifestRelativePath(String path) {
  final value = path.trim();
  if (!isSafeRelativePath(value)) {
    throw StateError('manifest artifact path is not safe');
  }
  return value;
}

String _requiredString(Map<String, Object?> json, String key) {
  return _requiredStringValue(json[key], key);
}

String _requiredStringValue(Object? value, String key) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('remote model manifest $key must be a string');
  }
  return value.trim();
}

AqliEdgeModelFormat _parseManifestFormat(String value) {
  return switch (value.toLowerCase()) {
    'litert' => AqliEdgeModelFormat.litert,
    'onnx' => AqliEdgeModelFormat.onnx,
    _ => throw FormatException('unsupported model format: $value'),
  };
}

DateTime _parseManifestTimestamp(String value) {
  try {
    return DateTime.parse(value);
  } on FormatException {
    throw FormatException('invalid manifest timestamp: $value');
  }
}
