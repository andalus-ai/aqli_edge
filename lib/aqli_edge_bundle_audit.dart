import 'dart:convert';
import 'dart:io';

import 'aqli_edge_profile.dart';

const int defaultAqliEdgeNativePayloadBudgetBytes = 64 * 1024 * 1024;
const int defaultAqliEdgeBridgeBudgetBytes = 2 * 1024 * 1024;
const int defaultAqliEdgeLiteRtBudgetBytes = 24 * 1024 * 1024;
const int defaultAqliEdgeOnnxBudgetBytes = 32 * 1024 * 1024;
const String defaultAqliEdgeBundleAuditPlatform = AqliEdgeBundlePlatforms.all;

class AqliEdgeBundleAuditOptions {
  const AqliEdgeBundleAuditOptions({
    this.pluginRoot = '.',
    this.includeExampleArtifacts = true,
    this.targetPlatform = defaultAqliEdgeBundleAuditPlatform,
    this.nativePayloadBudgetBytes = defaultAqliEdgeNativePayloadBudgetBytes,
    this.bridgeBudgetBytes = defaultAqliEdgeBridgeBudgetBytes,
    this.liteRtBudgetBytes = defaultAqliEdgeLiteRtBudgetBytes,
    this.onnxBudgetBytes = defaultAqliEdgeOnnxBudgetBytes,
  });

  final String pluginRoot;
  final bool includeExampleArtifacts;
  final String targetPlatform;
  final int nativePayloadBudgetBytes;
  final int bridgeBudgetBytes;
  final int liteRtBudgetBytes;
  final int onnxBudgetBytes;
}

class AqliEdgeBundleAuditEntry {
  const AqliEdgeBundleAuditEntry({
    required this.label,
    required this.category,
    required this.relativePath,
    required this.absolutePath,
    required this.bytes,
    this.packaged = false,
    this.platform = AqliEdgeBundlePlatforms.shared,
  });

  final String label;
  final String category;
  final String relativePath;
  final String absolutePath;
  final int bytes;
  final bool packaged;
  final String platform;

  String get sizeLabel => aqliEdgeFormatBytes(bytes);

  bool get isNativeRuntime {
    return switch (category) {
      AqliEdgeBundleCategories.bridge ||
      AqliEdgeBundleCategories.litert ||
      AqliEdgeBundleCategories.onnx ||
      AqliEdgeBundleCategories.otherNative => true,
      _ => false,
    };
  }

  bool get isPackagedNativeRuntime => packaged && isNativeRuntime;

  Map<String, Object> toJson() {
    return {
      'label': label,
      'category': category,
      'relativePath': relativePath,
      'absolutePath': absolutePath,
      'bytes': bytes,
      'size': sizeLabel,
      'packaged': packaged,
      'platform': platform,
    };
  }
}

class AqliEdgeBundleAuditReport {
  const AqliEdgeBundleAuditReport({
    required this.pluginRoot,
    required this.profile,
    this.nativeRuntimeInfo,
    required this.targetPlatform,
    required this.entries,
    required this.findings,
    required this.notes,
    required this.nativePayloadBudgetBytes,
    required this.bridgeBudgetBytes,
    required this.liteRtBudgetBytes,
    required this.onnxBudgetBytes,
  });

  final String pluginRoot;
  final AqliEdgeProfile profile;
  final AqliEdgeNativeRuntimeInfo? nativeRuntimeInfo;
  final String targetPlatform;
  final List<AqliEdgeBundleAuditEntry> entries;
  final List<String> findings;
  final List<String> notes;
  final int nativePayloadBudgetBytes;
  final int bridgeBudgetBytes;
  final int liteRtBudgetBytes;
  final int onnxBudgetBytes;

  Iterable<AqliEdgeBundleAuditEntry> get packagedNativeEntries {
    return targetEntries.where((entry) => entry.isPackagedNativeRuntime);
  }

  Iterable<AqliEdgeBundleAuditEntry> get targetEntries {
    return entries.where(
      (entry) =>
          AqliEdgeBundlePlatforms.matchesTarget(entry.platform, targetPlatform),
    );
  }

  Iterable<AqliEdgeBundleAuditEntry> get bridgeEntries {
    return packagedNativeEntries.where(
      (entry) => entry.category == AqliEdgeBundleCategories.bridge,
    );
  }

  Iterable<AqliEdgeBundleAuditEntry> get litertEntries {
    return packagedNativeEntries.where(
      (entry) => entry.category == AqliEdgeBundleCategories.litert,
    );
  }

  Iterable<AqliEdgeBundleAuditEntry> get onnxEntries {
    return packagedNativeEntries.where(
      (entry) => entry.category == AqliEdgeBundleCategories.onnx,
    );
  }

  int get assetBytes => _sum(
    entries.where(
      (entry) =>
          AqliEdgeBundlePlatforms.matchesTarget(
            entry.platform,
            targetPlatform,
          ) &&
          entry.category == AqliEdgeBundleCategories.asset,
    ),
  );

  int get packagedNativePayloadBytes => _sum(packagedNativeEntries);

  int get bridgeBytes => _sum(bridgeEntries);

  int get litertBytes => _sum(litertEntries);

  int get onnxBytes => _sum(onnxEntries);

  int get exampleArtifactBytes => _sum(
    targetEntries.where((entry) => entry.category.startsWith('example-')),
  );

  bool get nativePayloadBudgetExceeded {
    return packagedNativePayloadBytes > nativePayloadBudgetBytes;
  }

  bool get bridgeBudgetExceeded {
    return bridgeBytes > bridgeBudgetBytes;
  }

  bool get liteRtBudgetExceeded {
    return litertBytes > liteRtBudgetBytes;
  }

  bool get onnxBudgetExceeded {
    return onnxBytes > onnxBudgetBytes;
  }

  bool get anyBudgetExceeded {
    return nativePayloadBudgetExceeded ||
        bridgeBudgetExceeded ||
        liteRtBudgetExceeded ||
        onnxBudgetExceeded;
  }

  String get summary {
    return 'Packaged native payload: '
        '${aqliEdgeFormatBytes(packagedNativePayloadBytes)} '
        '(bridge ${aqliEdgeFormatBytes(bridgeBytes)}, '
        'LiteRT ${aqliEdgeFormatBytes(litertBytes)}, '
        'ONNX ${aqliEdgeFormatBytes(onnxBytes)})';
  }

  Map<String, Object?> toJson() {
    return {
      'pluginRoot': pluginRoot,
      'targetPlatform': targetPlatform,
      'profile': profile.toMap(),
      'nativeRuntimeInfo': nativeRuntimeInfo?.toMap(),
      'budgets': {
        'nativePayloadBytes': nativePayloadBudgetBytes,
        'nativePayload': aqliEdgeFormatBytes(nativePayloadBudgetBytes),
        'bridgeBytes': bridgeBudgetBytes,
        'bridge': aqliEdgeFormatBytes(bridgeBudgetBytes),
        'litertBytes': liteRtBudgetBytes,
        'litert': aqliEdgeFormatBytes(liteRtBudgetBytes),
        'onnxBytes': onnxBudgetBytes,
        'onnx': aqliEdgeFormatBytes(onnxBudgetBytes),
      },
      'totals': {
        'assetsBytes': assetBytes,
        'assets': aqliEdgeFormatBytes(assetBytes),
        'packagedNativePayloadBytes': packagedNativePayloadBytes,
        'packagedNativePayload': aqliEdgeFormatBytes(
          packagedNativePayloadBytes,
        ),
        'bridgeBytes': bridgeBytes,
        'bridge': aqliEdgeFormatBytes(bridgeBytes),
        'litertBytes': litertBytes,
        'litert': aqliEdgeFormatBytes(litertBytes),
        'onnxBytes': onnxBytes,
        'onnx': aqliEdgeFormatBytes(onnxBytes),
        'exampleArtifactBytes': exampleArtifactBytes,
        'exampleArtifacts': aqliEdgeFormatBytes(exampleArtifactBytes),
      },
      'entries': entries.map((entry) => entry.toJson()).toList(),
      'targetEntries': targetEntries.map((entry) => entry.toJson()).toList(),
      'findings': findings,
      'notes': notes,
    };
  }

  String toMarkdown() {
    final buffer = StringBuffer()
      ..writeln('Aqli Edge mobile bundle audit')
      ..writeln('Root: $pluginRoot')
      ..writeln('Platform: $targetPlatform')
      ..writeln(
        'Formats: ${profile.formats.map((format) => format.value).join(', ')}',
      )
      ..writeln(
        'Features: '
        '${profile.features.map((feature) => feature.value).join(', ')}',
      )
      ..writeln(summary)
      ..writeln(
        'Budget: ${aqliEdgeFormatBytes(nativePayloadBudgetBytes)} native '
        'payload, ${aqliEdgeFormatBytes(bridgeBudgetBytes)} bridge, '
        '${aqliEdgeFormatBytes(liteRtBudgetBytes)} LiteRT, '
        '${aqliEdgeFormatBytes(onnxBudgetBytes)} ONNX',
      )
      ..writeln();

    _writeSection(buffer, 'Packaged Native Runtime', packagedNativeEntries);
    _writeSection(
      buffer,
      'Assets',
      targetEntries.where(
        (entry) => entry.category == AqliEdgeBundleCategories.asset,
      ),
    );
    _writeSection(
      buffer,
      'Example Artifacts',
      targetEntries.where((entry) => entry.category.startsWith('example-')),
    );

    if (findings.isEmpty) {
      buffer.writeln('Findings: none');
    } else {
      buffer.writeln('Findings:');
      for (final finding in findings) {
        buffer.writeln('- $finding');
      }
    }
    if (notes.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Notes:');
      for (final note in notes) {
        buffer.writeln('- $note');
      }
    }
    return buffer.toString().trimRight();
  }

  static int _sum(Iterable<AqliEdgeBundleAuditEntry> entries) {
    return entries.fold(0, (total, entry) => total + entry.bytes);
  }

  static void _writeSection(
    StringBuffer buffer,
    String title,
    Iterable<AqliEdgeBundleAuditEntry> entries,
  ) {
    final sorted = entries.toList(growable: false)
      ..sort((left, right) => right.bytes.compareTo(left.bytes));
    if (sorted.isEmpty) {
      return;
    }
    buffer.writeln('$title:');
    for (final entry in sorted) {
      buffer.writeln(
        '- ${entry.label}: ${entry.sizeLabel} '
        '(${entry.platform}, ${entry.relativePath})',
      );
    }
    buffer.writeln();
  }
}

class AqliEdgeBundleAuditor {
  const AqliEdgeBundleAuditor({
    this.options = const AqliEdgeBundleAuditOptions(),
  });

  final AqliEdgeBundleAuditOptions options;

  AqliEdgeBundleAuditReport audit() {
    final root = _resolvePluginRoot(options.pluginRoot);
    final entries = <AqliEdgeBundleAuditEntry>[];
    final findings = <String>[];
    final notes = <String>[];

    final profileMap = _readJsonMap(root, 'assets/aqli_edge_profile.json');
    final buildMap = _readJsonMap(root, 'assets/aqli_edge_build.json');
    final profile = AqliEdgeProfile.fromMap(
      profileMap ?? buildMap ?? const <String, Object?>{},
    );
    final nativeRuntimeInfo = buildMap == null
        ? null
        : AqliEdgeNativeRuntimeInfo.fromMap(buildMap);

    _addAsset(entries, root, 'assets/aqli_edge_profile.json');
    _addAsset(entries, root, 'assets/aqli_edge_build.json');
    _addNativeBuildOutput(entries, root);
    _addPlatformNativeLibraries(entries, root);
    if (options.includeExampleArtifacts) {
      _addExampleArtifacts(entries, root);
    }

    final targetPlatform = AqliEdgeBundlePlatforms.normalize(
      options.targetPlatform,
    );
    final targetEntries = _targetEntries(
      entries,
      targetPlatform,
    ).toList(growable: false);

    _addBridgeFindings(findings, targetPlatform, targetEntries);
    _addFormatFindings(
      findings,
      profile,
      nativeRuntimeInfo,
      targetEntries,
      targetPlatform,
    );
    _addDuplicateRuntimeFindings(findings, targetEntries);
    _addBudgetFindings(findings, targetEntries);
    _addManifestFindings(findings, notes, nativeRuntimeInfo);

    return AqliEdgeBundleAuditReport(
      pluginRoot: root.absolute.path,
      profile: profile,
      nativeRuntimeInfo: nativeRuntimeInfo,
      targetPlatform: targetPlatform,
      entries: List.unmodifiable(entries),
      findings: List.unmodifiable(findings),
      notes: List.unmodifiable(notes),
      nativePayloadBudgetBytes: options.nativePayloadBudgetBytes,
      bridgeBudgetBytes: options.bridgeBudgetBytes,
      liteRtBudgetBytes: options.liteRtBudgetBytes,
      onnxBudgetBytes: options.onnxBudgetBytes,
    );
  }

  Directory _resolvePluginRoot(String value) {
    final candidate = _normalizedDirectory(Directory(value));
    if (File(_join(candidate.path, 'pubspec.yaml')).existsSync() &&
        Directory(_join(candidate.path, 'macos')).existsSync()) {
      return candidate;
    }

    final nested = _normalizedDirectory(
      Directory(_join(candidate.path, 'mobile/aqli_edge')),
    );
    if (File(_join(nested.path, 'pubspec.yaml')).existsSync()) {
      return nested;
    }

    return candidate;
  }

  Directory _normalizedDirectory(Directory directory) {
    final suffix = '${Platform.pathSeparator}.';
    final absolutePath = directory.absolute.path;
    if (absolutePath.endsWith(suffix)) {
      return Directory(absolutePath.substring(0, absolutePath.length - 2));
    }
    return directory.absolute;
  }

  Map<String, Object?>? _readJsonMap(Directory root, String relativePath) {
    final file = File(_join(root.path, relativePath));
    if (!file.existsSync()) {
      return null;
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
    return null;
  }

  void _addAsset(
    List<AqliEdgeBundleAuditEntry> entries,
    Directory root,
    String relativePath,
  ) {
    final file = File(_join(root.path, relativePath));
    if (!file.existsSync()) {
      return;
    }
    entries.add(
      _entry(
        root: root,
        entity: file,
        label: relativePath.split('/').last,
        category: AqliEdgeBundleCategories.asset,
        platform: AqliEdgeBundlePlatforms.shared,
      ),
    );
  }

  void _addNativeBuildOutput(
    List<AqliEdgeBundleAuditEntry> entries,
    Directory root,
  ) {
    final file = File(
      _join(root.path, 'native/dist/lib/libaqli_edge_runtime.dylib'),
    );
    if (!file.existsSync()) {
      return;
    }
    entries.add(
      _entry(
        root: root,
        entity: file,
        label: 'Aqli native bridge build output',
        category: AqliEdgeBundleCategories.nativeBuildOutput,
        platform: AqliEdgeBundlePlatforms.host,
      ),
    );
  }

  void _addPlatformNativeLibraries(
    List<AqliEdgeBundleAuditEntry> entries,
    Directory root,
  ) {
    const platformLibraryDirs = {
      'macos/Libraries': AqliEdgeBundlePlatforms.macos,
      'ios/Libraries': AqliEdgeBundlePlatforms.ios,
      'android/src/main/jniLibs': AqliEdgeBundlePlatforms.android,
    };
    for (final entry in platformLibraryDirs.entries) {
      final relativeDir = entry.key;
      final platform = entry.value;
      final directory = Directory(_join(root.path, relativeDir));
      if (!directory.existsSync()) {
        continue;
      }
      for (final file in _files(directory)) {
        final category = _nativeLibraryCategory(file.path);
        if (category == null) {
          continue;
        }
        entries.add(
          _entry(
            root: root,
            entity: file,
            label: _nativeLibraryLabel(file.path, category),
            category: category,
            packaged: true,
            platform: platform,
          ),
        );
      }
    }
  }

  void _addExampleArtifacts(
    List<AqliEdgeBundleAuditEntry> entries,
    Directory root,
  ) {
    final apkRoot = Directory(_join(root.path, 'example/build/app/outputs'));
    if (apkRoot.existsSync()) {
      for (final file in _files(apkRoot)) {
        if (file.path.toLowerCase().endsWith('.apk')) {
          entries.add(
            _entry(
              root: root,
              entity: file,
              label: 'Android example APK',
              category: AqliEdgeBundleCategories.exampleAndroid,
              platform: AqliEdgeBundlePlatforms.android,
            ),
          );
        }
      }
    }

    for (final relativeDir in const [
      'example/build/macos/Build/Products',
      'example/build/ios',
    ]) {
      final directory = Directory(_join(root.path, relativeDir));
      if (!directory.existsSync()) {
        continue;
      }
      for (final app in _directories(directory)) {
        if (!app.path.toLowerCase().endsWith('.app')) {
          continue;
        }
        entries.add(
          _entry(
            root: root,
            entity: app,
            label: app.path.contains('${Platform.pathSeparator}macos')
                ? 'macOS example app'
                : 'iOS example app',
            category: app.path.contains('${Platform.pathSeparator}macos')
                ? AqliEdgeBundleCategories.exampleMacos
                : AqliEdgeBundleCategories.exampleIos,
            platform: app.path.contains('${Platform.pathSeparator}macos')
                ? AqliEdgeBundlePlatforms.macos
                : AqliEdgeBundlePlatforms.ios,
          ),
        );
      }
    }
  }

  void _addFormatFindings(
    List<String> findings,
    AqliEdgeProfile profile,
    AqliEdgeNativeRuntimeInfo? nativeRuntimeInfo,
    List<AqliEdgeBundleAuditEntry> entries,
    String targetPlatform,
  ) {
    for (final format in AqliEdgeModelFormat.values) {
      final selected = profile.supportsFormat(format);
      final packaged = _packagedEntriesForFormat(entries, format).isNotEmpty;
      final linked = _manifestLinkedForTarget(
        nativeRuntimeInfo,
        format,
        targetPlatform,
      );
      final label = _formatLabel(format);

      if (selected && !packaged) {
        findings.add(
          '$label is selected in the mobile profile, but no packaged '
          '$label native library was found.',
        );
      }
      if (linked && !packaged) {
        findings.add(
          'Build manifest says $label is linked, but the platform bundle '
          'does not contain a packaged $label native library.',
        );
      }
      if (!selected && packaged) {
        findings.add(
          '$label native libraries are packaged even though the mobile '
          'profile does not select $label; remove them for a smaller bundle.',
        );
      }
    }
  }

  bool _manifestLinkedForTarget(
    AqliEdgeNativeRuntimeInfo? nativeRuntimeInfo,
    AqliEdgeModelFormat format,
    String targetPlatform,
  ) {
    if (nativeRuntimeInfo == null) {
      return false;
    }
    return switch (targetPlatform) {
      AqliEdgeBundlePlatforms.android =>
        nativeRuntimeInfo.androidRuntimePackagedForFormat(format),
      AqliEdgeBundlePlatforms.ios => false,
      _ => nativeRuntimeInfo.runtimeLinkedForFormat(format),
    };
  }

  void _addBridgeFindings(
    List<String> findings,
    String targetPlatform,
    List<AqliEdgeBundleAuditEntry> entries,
  ) {
    if (targetPlatform == AqliEdgeBundlePlatforms.all) {
      return;
    }
    final hasPackagedBridge = entries.any(
      (entry) =>
          entry.packaged && entry.category == AqliEdgeBundleCategories.bridge,
    );
    if (hasPackagedBridge) {
      return;
    }
    findings.add(
      'No packaged Aqli native bridge was found for $targetPlatform; '
      'package libaqli_edge_runtime for this target before shipping.',
    );
  }

  void _addDuplicateRuntimeFindings(
    List<String> findings,
    List<AqliEdgeBundleAuditEntry> entries,
  ) {
    final groups = <String, List<AqliEdgeBundleAuditEntry>>{};
    for (final entry in entries.where(
      (entry) => entry.isPackagedNativeRuntime,
    )) {
      final key = _runtimeAliasKey(entry);
      if (key == null) {
        continue;
      }
      groups.putIfAbsent(key, () => []).add(entry);
    }

    for (final group in groups.values) {
      if (group.length < 2) {
        continue;
      }
      final sizes = group.map((entry) => entry.bytes).toSet();
      if (sizes.length != 1) {
        continue;
      }
      findings.add(
        'Duplicate ${group.first.label} aliases are packaged '
        '(${group.map((entry) => entry.relativePath).join(', ')}); keep one '
        'copy or use a symlink/install-name compatible alias to reduce size.',
      );
    }
  }

  void _addBudgetFindings(
    List<String> findings,
    List<AqliEdgeBundleAuditEntry> entries,
  ) {
    final packagedNativeBytes = entries
        .where((entry) => entry.isPackagedNativeRuntime)
        .fold(0, (total, entry) => total + entry.bytes);
    if (packagedNativeBytes > options.nativePayloadBudgetBytes) {
      findings.add(
        'Packaged native payload is '
        '${aqliEdgeFormatBytes(packagedNativeBytes)}, above the '
        '${aqliEdgeFormatBytes(options.nativePayloadBudgetBytes)} '
        'small-edge budget.',
      );
    }

    final bridgeBytes = entries
        .where(
          (entry) =>
              entry.isPackagedNativeRuntime &&
              entry.category == AqliEdgeBundleCategories.bridge,
        )
        .fold(0, (total, entry) => total + entry.bytes);
    if (bridgeBytes > options.bridgeBudgetBytes) {
      findings.add(
        'Aqli bridge is ${aqliEdgeFormatBytes(bridgeBytes)}, above the '
        '${aqliEdgeFormatBytes(options.bridgeBudgetBytes)} bridge budget.',
      );
    }

    final liteRtBytes = entries
        .where(
          (entry) =>
              entry.isPackagedNativeRuntime &&
              entry.category == AqliEdgeBundleCategories.litert,
        )
        .fold(0, (total, entry) => total + entry.bytes);
    if (liteRtBytes > options.liteRtBudgetBytes) {
      findings.add(
        'LiteRT native payload is ${aqliEdgeFormatBytes(liteRtBytes)}, '
        'above the ${aqliEdgeFormatBytes(options.liteRtBudgetBytes)} '
        'LiteRT budget.',
      );
    }

    final onnxBytes = entries
        .where(
          (entry) =>
              entry.isPackagedNativeRuntime &&
              entry.category == AqliEdgeBundleCategories.onnx,
        )
        .fold(0, (total, entry) => total + entry.bytes);
    if (onnxBytes > options.onnxBudgetBytes) {
      findings.add(
        'ONNX native payload is ${aqliEdgeFormatBytes(onnxBytes)}, '
        'above the ${aqliEdgeFormatBytes(options.onnxBudgetBytes)} '
        'ONNX budget.',
      );
    }
  }

  void _addManifestFindings(
    List<String> findings,
    List<String> notes,
    AqliEdgeNativeRuntimeInfo? nativeRuntimeInfo,
  ) {
    if (nativeRuntimeInfo == null) {
      findings.add(
        'Build manifest is missing; run the mobile builder before auditing '
        'linked runtime details.',
      );
      return;
    }

    if (nativeRuntimeInfo.usesAqliCli || nativeRuntimeInfo.usesAqliJvmRuntime) {
      findings.add(
        'Build manifest reports a hosted Aqli runtime path; mobile edge '
        'should use the native bridge, not CLI/JVM execution.',
      );
    }

    for (final library in nativeRuntimeInfo.invalidNativeLibraries) {
      findings.add(
        'Invalid native library: ${library.label} at ${library.path} '
        '(${library.kind}).',
      );
    }
    for (final library in nativeRuntimeInfo.optionalInvalidNativeLibraries) {
      notes.add(
        'Optional native library was ignored: ${library.label} at '
        '${library.path} is not a native library (${library.kind}).',
      );
    }
  }

  Iterable<AqliEdgeBundleAuditEntry> _packagedEntriesForFormat(
    List<AqliEdgeBundleAuditEntry> entries,
    AqliEdgeModelFormat format,
  ) {
    final category = switch (format) {
      AqliEdgeModelFormat.litert => AqliEdgeBundleCategories.litert,
      AqliEdgeModelFormat.onnx => AqliEdgeBundleCategories.onnx,
    };
    return entries.where(
      (entry) => entry.packaged && entry.category == category,
    );
  }

  AqliEdgeBundleAuditEntry _entry({
    required Directory root,
    required FileSystemEntity entity,
    required String label,
    required String category,
    bool packaged = false,
    required String platform,
  }) {
    return AqliEdgeBundleAuditEntry(
      label: label,
      category: category,
      relativePath: _relativePath(root, entity),
      absolutePath: entity.absolute.path,
      bytes: _entityBytes(entity),
      packaged: packaged,
      platform: platform,
    );
  }

  Iterable<AqliEdgeBundleAuditEntry> _targetEntries(
    List<AqliEdgeBundleAuditEntry> entries,
    String targetPlatform,
  ) {
    return entries.where(
      (entry) =>
          AqliEdgeBundlePlatforms.matchesTarget(entry.platform, targetPlatform),
    );
  }

  Iterable<FileSystemEntity> _files(Directory directory) {
    try {
      return directory
          .listSync(recursive: true, followLinks: false)
          .where(
            (entity) =>
                entity is File ||
                (entity is Link && _linkLooksLikeFile(entity)),
          );
    } on FileSystemException {
      return const [];
    }
  }

  bool _linkLooksLikeFile(Link link) {
    try {
      final type = FileSystemEntity.typeSync(link.path, followLinks: true);
      return type == FileSystemEntityType.file ||
          type == FileSystemEntityType.notFound;
    } on FileSystemException {
      return false;
    }
  }

  Iterable<Directory> _directories(Directory directory) {
    try {
      return directory
          .listSync(recursive: true, followLinks: false)
          .whereType<Directory>();
    } on FileSystemException {
      return const [];
    }
  }

  String? _nativeLibraryCategory(String path) {
    final lower = path.toLowerCase();
    if (!(lower.endsWith('.dylib') ||
        lower.endsWith('.so') ||
        lower.endsWith('.a'))) {
      return null;
    }
    if (lower.contains('aqli_edge_runtime')) {
      return AqliEdgeBundleCategories.bridge;
    }
    if (lower.contains('onnxruntime') || lower.contains('onnx')) {
      return AqliEdgeBundleCategories.onnx;
    }
    if (lower.contains('litert') ||
        lower.contains('tensorflowlite') ||
        lower.contains('tflite')) {
      return AqliEdgeBundleCategories.litert;
    }
    return AqliEdgeBundleCategories.otherNative;
  }

  String _nativeLibraryLabel(String path, String category) {
    return switch (category) {
      AqliEdgeBundleCategories.bridge => 'Aqli native bridge',
      AqliEdgeBundleCategories.litert => 'LiteRT runtime',
      AqliEdgeBundleCategories.onnx => 'ONNX runtime',
      _ => path.split(Platform.pathSeparator).last,
    };
  }

  String? _runtimeAliasKey(AqliEdgeBundleAuditEntry entry) {
    final name = entry.relativePath.split('/').last.toLowerCase();
    if (name.startsWith('libonnxruntime')) {
      return '${entry.platform}:onnxruntime';
    }
    return null;
  }

  String _relativePath(Directory root, FileSystemEntity entity) {
    final rootPath = root.absolute.path;
    final entityPath = entity.absolute.path;
    if (entityPath == rootPath) {
      return '.';
    }
    final prefix = '$rootPath${Platform.pathSeparator}';
    if (entityPath.startsWith(prefix)) {
      return entityPath.substring(prefix.length).replaceAll(r'\', '/');
    }
    return entityPath.replaceAll(r'\', '/');
  }

  int _entityBytes(FileSystemEntity entity) {
    try {
      if (entity is File) {
        return entity.lengthSync();
      }
      if (entity is Link) {
        return entity.targetSync().length;
      }
      if (entity is Directory) {
        return entity
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .fold(0, (total, file) => total + file.lengthSync());
      }
    } on FileSystemException {
      return 0;
    }
    return 0;
  }

  String _formatLabel(AqliEdgeModelFormat format) {
    return switch (format) {
      AqliEdgeModelFormat.litert => 'LiteRT',
      AqliEdgeModelFormat.onnx => 'ONNX',
    };
  }

  String _join(String left, String right) {
    if (left.endsWith(Platform.pathSeparator)) {
      return '$left$right';
    }
    return '$left${Platform.pathSeparator}$right';
  }
}

class AqliEdgeBundleCategories {
  const AqliEdgeBundleCategories._();

  static const asset = 'asset';
  static const bridge = 'aqli-bridge';
  static const litert = 'litert';
  static const onnx = 'onnx';
  static const otherNative = 'other-native';
  static const nativeBuildOutput = 'native-build-output';
  static const exampleAndroid = 'example-android';
  static const exampleMacos = 'example-macos';
  static const exampleIos = 'example-ios';
}

class AqliEdgeBundlePlatforms {
  const AqliEdgeBundlePlatforms._();

  static const all = 'all';
  static const android = 'android';
  static const ios = 'ios';
  static const macos = 'macos';
  static const shared = 'shared';
  static const host = 'host';

  static const values = [all, android, ios, macos];

  static bool isValidTarget(String value) {
    return values.contains(normalize(value));
  }

  static bool matchesTarget(String platform, String targetPlatform) {
    final normalizedTarget = normalize(targetPlatform);
    if (normalizedTarget == all) {
      return true;
    }
    return platform == normalizedTarget || platform == shared;
  }

  static String normalize(String value) {
    return value.trim().toLowerCase();
  }
}

String aqliEdgeFormatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final units = ['KiB', 'MiB', 'GiB'];
  var value = bytes / 1024.0;
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex += 1;
  }
  final precision = value >= 100 || value == value.roundToDouble() ? 0 : 1;
  return '${value.toStringAsFixed(precision)} ${units[unitIndex]}';
}
