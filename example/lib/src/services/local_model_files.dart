import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import 'import_path_helpers.dart';
import 'local_file_copy.dart';
import 'local_model_import_cache.dart';
export 'local_file_copy.dart';
export 'local_model_companion_imports.dart';
export 'local_model_import_cache.dart';
export 'local_tokenizer_discovery.dart';

class LocalModelNativeImportResult {
  const LocalModelNativeImportResult({
    required this.imported,
    required this.metadata,
  });

  final LocalFileCopyResult imported;
  final LocalModelImportMetadata metadata;

  File get file => imported.file;
}

String safeImportedModelDirectoryName(String sourcePath) {
  return safeImportDirectoryName(sourcePath, fallbackName: 'model');
}

String safeImportedFilename(String sourcePath) {
  return safeImportFilename(sourcePath, fallbackName: 'model');
}

File importedLocalModelTarget({
  required Directory importRoot,
  required String sourcePath,
}) {
  return File(
    p.join(
      importRoot.path,
      safeImportedModelDirectoryName(sourcePath),
      safeImportedFilename(sourcePath),
    ),
  );
}

Future<LocalModelNativeImportResult> importLocalModelFileForNative({
  required File source,
  required Directory importRoot,
  void Function(String message)? onLog,
}) async {
  final imported = await copyLocalFileIfNeeded(
    source,
    importedLocalModelTarget(importRoot: importRoot, sourcePath: source.path),
    label: 'model',
    onLog: onLog,
  );
  final metadata = LocalModelImportMetadata(
    importedPath: imported.file.path,
    originalPath: source.path,
    bytes: imported.bytes,
    cached: imported.cached,
    modelFormat: AqliEdgeModelFormat.fromPath(imported.file.path)?.value,
  );
  await writeLocalModelImportManifest(
    importedModel: imported.file,
    metadata: metadata,
    onLog: onLog,
  );
  return LocalModelNativeImportResult(imported: imported, metadata: metadata);
}
