import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

String initialTokenizerDirectory(String modelPath) {
  final home = Platform.environment['HOME'];
  if (home != null && home.trim().isNotEmpty) {
    for (final hint in aqliTokenizerSearchHints(modelPath)) {
      final likelyGemmaDir = Directory(
        p.join(
          home,
          '.aqli',
          'models',
          'blobs',
          'google',
          hint,
          'google__$hint',
        ),
      );
      if (_safeDirectoryExistsSync(likelyGemmaDir)) {
        return likelyGemmaDir.path;
      }
    }
    return p.join(home, '.aqli', 'models', 'blobs');
  }
  return p.dirname(modelPath);
}

Future<File?> findCompanionTokenizerFile(
  File sourceModel, {
  List<Directory>? aqliModelRoots,
  List<File>? aqliModelIndexFiles,
}) async {
  final modelDir = Directory(p.dirname(sourceModel.path));
  final sameDirectoryTokenizer = File(p.join(modelDir.path, 'tokenizer.json'));
  if (await _safeFileExists(sameDirectoryTokenizer)) {
    return sameDirectoryTokenizer;
  }

  final hints = aqliTokenizerSearchHints(sourceModel.path);
  if (hints.isEmpty) {
    return null;
  }

  final roots = <Directory>[modelDir];
  if (aqliModelRoots != null) {
    roots.addAll(aqliModelRoots);
  } else {
    final home = Platform.environment['HOME'];
    if (home != null && home.trim().isNotEmpty) {
      roots.addAll([
        Directory(p.join(home, '.aqli', 'models', 'blobs')),
        Directory(p.join(home, '.aqli', 'models', 'safetensors')),
      ]);
    }
  }

  for (final candidate in _likelyAqliTokenizerFiles(roots, hints)) {
    if (await _safeFileExists(candidate)) {
      return candidate;
    }
  }

  final indexedTokenizer = await _findTokenizerFromAqliIndexes(
    aqliModelIndexFiles ??
        (aqliModelRoots == null
            ? _defaultAqliModelIndexFiles()
            : const <File>[]),
    hints: hints,
  );
  if (indexedTokenizer != null) {
    return indexedTokenizer;
  }

  final seen = <String>{};
  for (final root in roots) {
    final normalized = p.normalize(root.path);
    if (!seen.add(normalized) || !await _safeDirectoryExists(root)) {
      continue;
    }
    final found = await _findTokenizerJsonRecursive(
      root,
      hints: hints,
      depth: 5,
    );
    if (found != null) {
      return found;
    }
  }
  return null;
}

List<String> aqliTokenizerSearchHints(String modelPath) {
  final hints = <String>[];
  final seen = <String>{};

  void addHint(String raw) {
    final normalized = _normalizeAqliTokenizerHint(raw);
    if (normalized.isEmpty || !seen.add(normalized)) {
      return;
    }
    hints.add(normalized);

    final repoSeparatorIndex = normalized.lastIndexOf('__');
    if (repoSeparatorIndex >= 0 && repoSeparatorIndex + 2 < normalized.length) {
      addHint(normalized.substring(repoSeparatorIndex + 2));
    }
  }

  addHint(p.basename(modelPath));
  final parent = p.dirname(modelPath);
  if (parent != '.' && parent != p.separator) {
    final parentName = p.basename(parent);
    final parentHint = _normalizeAqliTokenizerHint(parentName);
    if (_shouldUseParentTokenizerHint(
      rawParentName: parentName,
      parentHint: parentHint,
      currentHints: hints,
    )) {
      addHint(parentName);
    }
  }

  return hints;
}

Future<File?> _findTokenizerJsonRecursive(
  Directory dir, {
  required List<String> hints,
  required int depth,
}) async {
  if (depth < 0) {
    return null;
  }
  try {
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File &&
          p.basename(entity.path) == 'tokenizer.json' &&
          _pathMatchesAnyHint(entity.path, hints) &&
          await _safeFileExists(entity)) {
        return entity;
      }
      if (entity is Directory && depth > 0) {
        final found = await _findTokenizerJsonRecursive(
          entity,
          hints: hints,
          depth: depth - 1,
        );
        if (found != null) {
          return found;
        }
      }
    }
  } on FileSystemException {
    return null;
  }
  return null;
}

Iterable<File> _likelyAqliTokenizerFiles(
  List<Directory> roots,
  List<String> hints,
) sync* {
  const owners = ['google', 'litert-community'];
  final seen = <String>{};

  for (final root in roots) {
    for (final hint in hints) {
      final candidates = <File>[
        File(p.join(root.path, hint, 'tokenizer.json')),
        for (final owner in owners) ...[
          File(p.join(root.path, owner, hint, 'tokenizer.json')),
          File(
            p.join(root.path, owner, hint, '${owner}__$hint', 'tokenizer.json'),
          ),
          File(p.join(root.path, owner, '$hint-litert-lm', 'tokenizer.json')),
        ],
      ];

      for (final candidate in candidates) {
        final normalized = p.normalize(candidate.path);
        if (seen.add(normalized)) {
          yield candidate;
        }
      }
    }
  }
}

List<File> _defaultAqliModelIndexFiles() {
  final home = Platform.environment['HOME'];
  if (home == null || home.trim().isEmpty) {
    return const [];
  }
  final modelDir = p.join(home, '.aqli', 'models');
  return [
    File(p.join(modelDir, 'index.json')),
    File(p.join(modelDir, 'index.json.bak')),
  ];
}

Future<File?> _findTokenizerFromAqliIndexes(
  List<File> indexFiles, {
  required List<String> hints,
}) async {
  final seen = <String>{};
  for (final indexFile in indexFiles) {
    if (!await _safeFileExists(indexFile)) {
      continue;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(await indexFile.readAsString());
    } on FormatException {
      continue;
    } on FileSystemException {
      continue;
    }

    for (final entry in _aqliIndexEntries(decoded)) {
      if (!_aqliIndexEntryMatchesHints(entry, hints)) {
        continue;
      }
      for (final candidate in _aqliIndexTokenizerCandidates(entry)) {
        final normalized = p.normalize(candidate.path);
        if (!seen.add(normalized)) {
          continue;
        }
        if (await _safeFileExists(candidate)) {
          return candidate;
        }
      }
    }
  }
  return null;
}

Iterable<Map<String, Object?>> _aqliIndexEntries(Object? decoded) sync* {
  if (decoded is List) {
    for (final entry in decoded) {
      if (entry is Map) {
        yield Map<String, Object?>.from(entry);
      }
    }
    return;
  }
  if (decoded is! Map) {
    return;
  }
  for (final key in const ['models', 'entries', 'items']) {
    final value = decoded[key];
    if (value is! List) {
      continue;
    }
    for (final entry in value) {
      if (entry is Map) {
        yield Map<String, Object?>.from(entry);
      }
    }
  }
}

bool _aqliIndexEntryMatchesHints(
  Map<String, Object?> entry,
  List<String> hints,
) {
  final fields = <String>[
    for (final key in const ['id', 'modelId', 'name', 'path', 'blobPath'])
      if (entry[key] != null) entry[key].toString(),
    if (entry['files'] is List)
      for (final file in entry['files'] as List) file.toString(),
  ];
  return _pathMatchesAnyHint(fields.join(' '), hints);
}

Iterable<File> _aqliIndexTokenizerCandidates(Map<String, Object?> entry) sync* {
  final paths = <String>{
    for (final key in const ['path', 'blobPath'])
      if (entry[key] != null) entry[key].toString().trim(),
  }..removeWhere((path) => path.isEmpty || !p.isAbsolute(path));

  for (final path in paths) {
    yield File(p.join(path, 'tokenizer.json'));
    final parent = p.dirname(path);
    if (parent != path) {
      yield File(p.join(parent, 'tokenizer.json'));
    }
  }
}

String _normalizeAqliTokenizerHint(String raw) {
  var hint = raw.trim().toLowerCase();
  if (hint.isEmpty) {
    return '';
  }

  hint = hint.replaceAll('\\', '/');
  hint = p.basename(hint);
  hint = hint
      .replaceFirst(
        RegExp(r'(_qualcomm_[^.]+)?\.(litertlm|task|tflite|tfl)$'),
        '',
      )
      .replaceAll('-web', '')
      .replaceAll('-litert-lm', '')
      .replaceAll('-litert', '');
  hint = hint.replaceFirst(RegExp(r'^litert-community[/_]+'), '');
  hint = hint.replaceAll(RegExp(r'[^a-z0-9._-]+'), '-');
  hint = hint.replaceAll(RegExp(r'-+'), '-');
  return hint.replaceAll(RegExp(r'^[-_.]+|[-_.]+$'), '');
}

Future<bool> _safeFileExists(File file) async {
  try {
    return await file.exists();
  } on FileSystemException {
    return false;
  }
}

Future<bool> _safeDirectoryExists(Directory directory) async {
  try {
    return await directory.exists();
  } on FileSystemException {
    return false;
  }
}

bool _safeDirectoryExistsSync(Directory directory) {
  try {
    return directory.existsSync();
  } on FileSystemException {
    return false;
  }
}

bool _pathMatchesAnyHint(String path, List<String> hints) {
  final pathLower = path.toLowerCase();
  for (final hint in hints) {
    if (hint.isNotEmpty && pathLower.contains(hint)) {
      return true;
    }
  }
  return false;
}

bool _shouldUseParentTokenizerHint({
  required String rawParentName,
  required String parentHint,
  required List<String> currentHints,
}) {
  if (parentHint.isEmpty || currentHints.contains(parentHint)) {
    return false;
  }
  final rawLower = rawParentName.toLowerCase();
  return rawLower.contains('__') ||
      rawLower.contains('litert-community') ||
      parentHint.contains('gemma') ||
      rawLower.contains('-litert-lm');
}
