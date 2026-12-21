import 'package:aqli_edge/aqli_edge.dart';

class NativeCapabilityMatrixEntry {
  const NativeCapabilityMatrixEntry({
    required this.format,
    required this.mode,
    required this.status,
    required this.summary,
    required this.nextStep,
    required this.details,
  });

  final AqliEdgeModelFormat format;
  final AqliEdgeNativeOperationMode mode;
  final String status;
  final String summary;
  final String nextStep;
  final String details;

  String get key => '${format.value}/${mode.value}';

  String get panelLabel => 'Capability $key';

  String get panelValue => '$summary; next=$nextStep';

  String get logLine =>
      'Native capability $key: $summary; $details; '
      'next=$nextStep';

  String get diagnosticLine =>
      'capability.${format.value}.${mode.value}: '
      '$summary; $details; next=$nextStep';
}

class NativeCapabilityMatrixSummary {
  const NativeCapabilityMatrixSummary({
    required this.total,
    required this.ready,
    required this.blocked,
    required this.readyKeys,
    required this.blockedKeys,
    this.firstBlockedKey,
    this.firstBlockedNextStep,
  });

  final int total;
  final int ready;
  final int blocked;
  final List<String> readyKeys;
  final List<String> blockedKeys;
  final String? firstBlockedKey;
  final String? firstBlockedNextStep;

  String get label {
    final parts = <String>['$ready ready', '$blocked blocked'];
    if (readyKeys.isNotEmpty) {
      parts.add('ready=${readyKeys.join(',')}');
    }
    if (blockedKeys.isNotEmpty) {
      parts.add('blocked=${blockedKeys.join(',')}');
    }
    return '${parts.join('; ')} ($total total)';
  }

  String get logLine => 'Native capability summary: $label';

  String get diagnosticLine => 'capabilities: $label';

  String get nextStepLabel {
    final key = firstBlockedKey?.trim();
    final nextStep = firstBlockedNextStep?.trim();
    if (key == null || key.isEmpty || nextStep == null || nextStep.isEmpty) {
      return 'All native capabilities are ready';
    }
    return '$key: $nextStep';
  }

  String get logNextLine => 'Native capability next: $nextStepLabel';

  String get diagnosticNextLine => 'capabilityNext: $nextStepLabel';
}

List<NativeCapabilityMatrixEntry> nativeCapabilityMatrixEntries(
  AqliEdgeNativeRuntimeInfo info,
  Iterable<AqliEdgeNativeDelegate> delegates,
) {
  final delegateList = delegates.toList(growable: false);
  return [
    for (final format in AqliEdgeModelFormat.values)
      for (final mode in AqliEdgeNativeOperationMode.values)
        _entryFor(info.modeContractFor(format, mode, delegateList)),
  ];
}

NativeCapabilityMatrixSummary nativeCapabilityMatrixSummary(
  Iterable<NativeCapabilityMatrixEntry> entries,
) {
  final entryList = entries.toList(growable: false);
  final readyEntries = entryList
      .where((entry) => entry.status == 'ready')
      .toList(growable: false);
  final blockedEntries = entryList
      .where((entry) => entry.status != 'ready')
      .toList(growable: false);
  return NativeCapabilityMatrixSummary(
    total: entryList.length,
    ready: readyEntries.length,
    blocked: blockedEntries.length,
    readyKeys: readyEntries.map((entry) => entry.key).toList(growable: false),
    blockedKeys: blockedEntries
        .map((entry) => entry.key)
        .toList(growable: false),
    firstBlockedKey: blockedEntries.isEmpty ? null : blockedEntries.first.key,
    firstBlockedNextStep: blockedEntries.isEmpty
        ? null
        : blockedEntries.first.nextStep,
  );
}

List<String> nativeCapabilityMatrixLogLines(
  AqliEdgeNativeRuntimeInfo info,
  Iterable<AqliEdgeNativeDelegate> delegates,
) {
  final entries = nativeCapabilityMatrixEntries(info, delegates);
  final summary = nativeCapabilityMatrixSummary(entries);
  return [
    summary.logLine,
    summary.logNextLine,
    ...entries.map((entry) => entry.logLine),
  ];
}

List<String> nativeCapabilityMatrixDiagnosticLines(
  AqliEdgeNativeRuntimeInfo info,
  Iterable<AqliEdgeNativeDelegate> delegates,
) {
  final entries = nativeCapabilityMatrixEntries(info, delegates);
  final summary = nativeCapabilityMatrixSummary(entries);
  return [
    summary.diagnosticLine,
    summary.diagnosticNextLine,
    ...entries.map((entry) => entry.diagnosticLine),
  ];
}

NativeCapabilityMatrixEntry _entryFor(AqliEdgeNativeModeContract contract) {
  final formatContract = contract.formatContract;
  final blockReason = _capabilityBlockReason(contract);
  final status = blockReason == null ? 'ready' : 'blocked';
  final summary = blockReason == null
      ? 'ready: ${contract.summary}'
      : 'blocked: $blockReason';
  return NativeCapabilityMatrixEntry(
    format: contract.format,
    mode: contract.mode,
    status: status,
    summary: summary,
    nextStep: contract.nextStep,
    details: [
      'format=${_readyLabel(formatContract.profileSupportsFormat)}',
      'feature=${_readyLabel(contract.profileSupportsFeature)}',
      'runtime=${_linkedLabel(formatContract.runtimeLinked)}',
      if (formatContract.delegateReported)
        'delegate=${_delegateState(formatContract.delegate!)}'
      else
        'delegate=not reported',
      'text=${_runnableLabel(formatContract.textGenerationRunnable)}',
      'android=${_packagedLabel(formatContract.androidRuntimePackaged)}',
    ].join(', '),
  );
}

String? _capabilityBlockReason(AqliEdgeNativeModeContract contract) {
  if (contract.isText) {
    return contract.textGenerationBlockReason;
  }
  return contract.blockReason;
}

String _delegateState(AqliEdgeNativeDelegate delegate) {
  if (delegate.runnable) {
    return 'runnable';
  }
  if (delegate.linked) {
    return 'linked/not runnable';
  }
  return 'missing';
}

String _linkedLabel(bool linked) => linked ? 'linked' : 'missing';

String _packagedLabel(bool packaged) => packaged ? 'packaged' : 'missing';

String _readyLabel(bool ready) => ready ? 'ready' : 'blocked';

String _runnableLabel(bool runnable) => runnable ? 'runnable' : 'not runnable';
