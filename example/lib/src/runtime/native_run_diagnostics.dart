import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import 'native_stop_sources.dart';

class NativeTokenCandidate {
  const NativeTokenCandidate({
    required this.tokenId,
    this.text = '',
    this.logit,
  });

  final int tokenId;
  final String text;
  final double? logit;

  String get displayText {
    final tokenText = text.isEmpty ? '' : ' "$text"';
    final logitText = logit == null ? '' : '@${logit!.toStringAsFixed(2)}';
    return '$tokenId$tokenText$logitText';
  }
}

class NativeRunDiagnostics {
  const NativeRunDiagnostics({
    this.promptSeed = '',
    this.inputPath = '',
    this.inputPrompt = '',
    this.inputStatus = '',
    this.inputRecovery = '',
    this.promptPreview = '',
    this.generated = '',
    this.stopTokens = '',
    this.decode = '',
    this.nextCandidates = '',
    this.candidates = const [],
    this.tokenizer = '',
  });

  final String promptSeed;
  final String inputPath;
  final String inputPrompt;
  final String inputStatus;
  final String inputRecovery;
  final String promptPreview;
  final String generated;
  final String stopTokens;
  final String decode;
  final String nextCandidates;
  final List<NativeTokenCandidate> candidates;
  final String tokenizer;

  bool get hasAny =>
      promptSeed.isNotEmpty ||
      inputPath.isNotEmpty ||
      inputPrompt.isNotEmpty ||
      inputStatus.isNotEmpty ||
      inputRecovery.isNotEmpty ||
      promptPreview.isNotEmpty ||
      generated.isNotEmpty ||
      stopTokens.isNotEmpty ||
      decode.isNotEmpty ||
      nextCandidates.isNotEmpty ||
      candidates.isNotEmpty ||
      tokenizer.isNotEmpty;

  NativeRunDiagnostics withInputRecovery(String value) {
    return NativeRunDiagnostics(
      promptSeed: promptSeed,
      inputPath: inputPath,
      inputPrompt: inputPrompt,
      inputStatus: inputStatus,
      inputRecovery: value,
      promptPreview: promptPreview,
      generated: generated,
      stopTokens: stopTokens,
      decode: decode,
      nextCandidates: nextCandidates,
      candidates: candidates,
      tokenizer: tokenizer,
    );
  }
}

NativeRunDiagnostics nativeRunDiagnostics(AqliEdgeTextResult result) {
  final promptSeed = nativePromptSeedText(result);
  final inputPath = visibleNativeText(result.inputPath);
  final inputPrompt = visibleNativeText(result.inputPrompt);
  final inputStatus = nativeInputStatusText(result);
  final promptPreview = visibleNativeText(result.promptTextPreview);
  final generated = nativeGeneratedTokenText(result);
  final stopTokens = nativeGenerationStopTokensText(result);
  final decode = nativeDecodeMetricsText(result);
  final candidates = nativeNextTokenCandidates(result);
  final nextCandidates = nativeNextTokenCandidatesText(result);
  final tokenizer = nativeTokenizerText(result);
  return NativeRunDiagnostics(
    promptSeed: promptSeed,
    inputPath: inputPath,
    inputPrompt: inputPrompt,
    inputStatus: inputStatus,
    promptPreview: promptPreview,
    generated: generated,
    stopTokens: stopTokens,
    decode: decode,
    nextCandidates: nextCandidates,
    candidates: candidates,
    tokenizer: tokenizer,
  );
}

String nativeInputStatusText(AqliEdgeTextResult result) {
  final inputPath = visibleNativeText(result.inputPath);
  final kind = visibleNativeText(result.inputKind);
  final message = visibleNativeText(result.inputMessage);
  final hasReadable = result.fields.containsKey('inputReadable');
  if (inputPath.isEmpty &&
      (kind.isEmpty || kind == 'none') &&
      (message.isEmpty || message == 'none') &&
      result.inputBytes <= 0) {
    return '';
  }
  final parts = <String>[
    if (kind.isNotEmpty && kind != 'none') kind,
    if (hasReadable) result.inputReadable ? 'readable' : 'not readable',
    if (result.inputBytes > 0) _formatNativeBytes(result.inputBytes),
    if (message.isNotEmpty && message != 'readable' && message != 'none')
      message,
  ];
  return parts.join(', ');
}

String nativePromptSeedLogLine(AqliEdgeTextResult result) {
  final text = nativePromptSeedText(result);
  return text.isEmpty ? '' : 'Runtime prompt seed: $text';
}

String nativePromptSeedText(AqliEdgeTextResult result) {
  if (result.promptTokenLimit <= 0) {
    return '';
  }
  final truncated = result.promptTruncated ? ' (truncated)' : '';
  final format = nativePromptFormatLabel(result.promptFormat);
  final formatSuffix = format.isEmpty ? '' : ' via $format';
  return '${result.promptTokenCount}/${result.promptTokenLimit} '
      'tokens$truncated$formatSuffix';
}

String nativePromptFormatLabel(String promptFormat) {
  final format = visibleNativeText(promptFormat);
  return switch (format) {
    'gemma-chat-template' || 'gemma4-chat-template' => 'Gemma chat template',
    'chatml-chat-template' => 'ChatML chat template',
    'llama3-chat-template' => 'Llama 3 chat template',
    'mistral-inst-template' => 'Mistral INST template',
    'gemma4-chat-preview' => 'Gemma chat preview',
    'word-preview' => 'word preview',
    'chat-template' => 'chat template',
    _ => format.replaceAll('-', ' '),
  };
}

String nativeGeneratedTokenText(AqliEdgeTextResult result) {
  if (result.generatedTokenCount <= 0 && result.requestedGeneratedTokens <= 0) {
    return '';
  }
  final stopText = nativeGeneratedStopText(result);
  final suffix = stopText.isEmpty ? '' : ' (stopped: $stopText)';
  final status = visibleNativeText(result.generatedTextStatus);
  final statusSuffix = status.isEmpty || status == 'text' ? '' : ' [$status]';
  if (result.requestedGeneratedTokens <= 0) {
    return '${result.generatedTokenCount} tokens$suffix$statusSuffix';
  }
  return '${result.generatedTokenCount}/${result.requestedGeneratedTokens} '
      'tokens$suffix$statusSuffix';
}

String nativeGeneratedStopText(AqliEdgeTextResult result) {
  if (!result.generatedStopped) {
    return '';
  }
  final stopText = visibleNativeText(result.generatedStopTokenText);
  if (stopText.isNotEmpty) {
    return stopText;
  }
  if (result.generatedStopTokenId >= 0) {
    return '${result.generatedStopTokenId}';
  }
  return '';
}

String nativeGenerationStopTokensText(AqliEdgeTextResult result) {
  if (result.generationStopTokenIds.isEmpty) {
    return '';
  }
  final source = visibleNativeText(result.generationStopSource);
  final suffix = nativeStopSourceSuffix(source);
  return '${result.generationStopTokenIds.join(', ')}$suffix';
}

String nativeDecodeMetricsText(AqliEdgeTextResult result) {
  final parts = <String>[];
  if (result.nativeCompiledCount > 0) {
    parts.add('compiled=${result.nativeCompiledCount}');
  }
  if (result.nativeInvokedCount > 0) {
    parts.add('invoked=${result.nativeInvokedCount}');
  }
  if (result.decodeCacheStatus.isNotEmpty) {
    parts.add('cache=${result.decodeCacheStatus}');
  }
  if (result.decodeSessionPrepareCount > 0 ||
      result.decodeSessionCacheHitCount > 0) {
    parts.add(
      'session=${result.decodeSessionPrepareCount} prepares/'
      '${result.decodeSessionCacheHitCount} hits',
    );
  }
  if (result.decodeSteps > 0) {
    final stepParts = <String>[];
    if (result.promptDecodeSteps > 0) {
      stepParts.add('prompt=${result.promptDecodeSteps}');
    }
    if (result.generatedDecodeSteps > 0) {
      stepParts.add('generated=${result.generatedDecodeSteps}');
    }
    final stepSuffix = stepParts.isEmpty ? '' : ' (${stepParts.join(', ')})';
    parts.add('steps=${result.decodeSteps}$stepSuffix');
  }
  if (result.decodeMillis > 0) {
    parts.add('time=${_formatNativeDuration(result.decodeMillis)}');
  }
  if (result.decodeSetupMillis > 0) {
    parts.add('setup=${_formatNativeDuration(result.decodeSetupMillis)}');
  }
  if (result.decodeLoopMillis > 0) {
    parts.add('loop=${_formatNativeDuration(result.decodeLoopMillis)}');
  }
  final millisPerStep = result.decodeLoopMillisPerStep > 0
      ? result.decodeLoopMillisPerStep
      : result.decodeMillisPerStep;
  if (millisPerStep > 0) {
    parts.add('step=${_formatNativeDuration(millisPerStep)}');
  }
  final stepsPerSecond = result.decodeLoopStepsPerSecond > 0
      ? result.decodeLoopStepsPerSecond
      : result.decodeStepsPerSecond;
  if (stepsPerSecond > 0) {
    parts.add('speed=${stepsPerSecond.toStringAsFixed(2)} step/s');
  }
  final generatedTokensPerSecond = result.generatedLoopTokensPerSecond > 0
      ? result.generatedLoopTokensPerSecond
      : result.generatedTokensPerSecond;
  if (generatedTokensPerSecond > 0) {
    parts.add('gen=${generatedTokensPerSecond.toStringAsFixed(2)} tok/s');
  }
  if (result.logitsBytes > 0) {
    parts.add('logits=${_formatNativeBytes(result.logitsBytes)}');
  }
  if (result.outputBytes > 0) {
    parts.add('out=${_formatNativeBytes(result.outputBytes)}');
  }
  return parts.join(', ');
}

String nativeTokenizerText(AqliEdgeTextResult result) {
  final status = visibleNativeText(result.tokenizerStatus);
  final mode = visibleNativeText(result.tokenizerMode);
  final generationConfig = visibleNativeText(result.generationConfigPath);
  final fileCache = _formatTextFileCache(
    result.textFileCacheMetrics,
    result.textFileCache,
  );
  final lookupCache = _formatTokenLookupCache(
    result.tokenLookupCacheMetrics,
    result.tokenLookupCache,
  );
  final textCache = _formatTokenLookupCache(
    result.tokenTextCacheMetrics,
    result.tokenTextCache,
  );
  final indexCache = _formatTokenizerIndexCache(
    result.tokenizerIndexCacheMetrics,
    result.tokenizerIndexCache,
  );
  final cacheParts = <String>[
    if (fileCache.isNotEmpty) 'file cache $fileCache',
    if (lookupCache.isNotEmpty) 'lookup cache $lookupCache',
    if (textCache.isNotEmpty) 'text cache $textCache',
    if (indexCache.isNotEmpty) 'index cache $indexCache',
  ];
  final cacheSuffix = cacheParts.isEmpty ? '' : ', ${cacheParts.join(', ')}';
  if (status.isEmpty && mode.isEmpty) {
    if (generationConfig.isEmpty) {
      return cacheParts.join(', ');
    }
    return 'generation config ready$cacheSuffix';
  }
  final sidecarSuffix = generationConfig.isEmpty ? '' : ', generation config';
  if (status.isEmpty) {
    return '$mode$sidecarSuffix$cacheSuffix';
  }
  if (mode.isEmpty) {
    return '$status$sidecarSuffix$cacheSuffix';
  }
  return '$status ($mode$sidecarSuffix$cacheSuffix)';
}

String? tokenizerImportStatusForRunResult(AqliEdgeTextResult result) {
  if (!result.tokenizerReady) {
    return null;
  }

  final tokenizerPath = visibleNativeText(result.tokenizerPath);
  if (tokenizerPath.isNotEmpty && tokenizerPath.toLowerCase() != 'ready') {
    final tokenizerName = p.basename(tokenizerPath).trim();
    if (tokenizerName.isNotEmpty) {
      return 'Ready: $tokenizerName';
    }
  }

  final mode = visibleNativeText(result.tokenizerMode);
  if (mode.isNotEmpty) {
    return 'Ready: $mode';
  }
  return 'Ready: tokenizer';
}

String? nativeNextTokenCandidatesLogLine(AqliEdgeTextResult result) {
  final text = nativeNextTokenCandidatesText(result);
  if (text.isEmpty) {
    return null;
  }
  return 'Runtime next candidates: $text';
}

String nativeNextTokenCandidatesText(AqliEdgeTextResult result) {
  final candidates = nativeNextTokenCandidates(result);
  if (candidates.isEmpty) {
    return '';
  }
  return candidates.map((candidate) => candidate.displayText).join(', ');
}

List<NativeTokenCandidate> nativeNextTokenCandidates(
  AqliEdgeTextResult result,
) {
  if (result.nextTopTokenIds.isEmpty) {
    return const [];
  }

  final tokenTexts = {
    for (final entry in result.nextTopTokenTextEntries)
      entry.tokenId: entry.text,
  };
  final logits = {
    for (final entry in result.topLogitEntries) entry.tokenId: entry.logit,
  };
  final candidates = <NativeTokenCandidate>[];
  for (final tokenId in result.nextTopTokenIds.take(5)) {
    candidates.add(
      NativeTokenCandidate(
        tokenId: tokenId,
        text: safeNativeTokenText(tokenTexts[tokenId]),
        logit: logits[tokenId],
      ),
    );
  }

  return List.unmodifiable(candidates);
}

String safeNativeTokenText(String? text) {
  final visible = visibleNativeText(text ?? '');
  if (visible.isEmpty) {
    return '';
  }
  return visible.replaceAll('\n', r'\n').replaceAll('\r', r'\r');
}

String visibleNativeText(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || trimmed == 'unresolved' || trimmed == 'none') {
    return '';
  }
  return trimmed;
}

String _formatTextFileCache(AqliEdgeTextFileCacheMetrics metrics, String raw) {
  if (!metrics.hasAny) {
    return visibleNativeText(raw);
  }
  final parts = <String>[];
  final reads = <String>[];
  if (metrics.hits > 0) {
    reads.add('${metrics.hits} ${metrics.hits == 1 ? 'hit' : 'hits'}');
  }
  if (metrics.misses > 0) {
    reads.add('${metrics.misses} ${metrics.misses == 1 ? 'miss' : 'misses'}');
  }
  if (metrics.ownedReads > 0) {
    reads.add(
      '${metrics.ownedReads} owned '
      '${metrics.ownedReads == 1 ? 'read' : 'reads'}',
    );
  }
  parts.add(reads.isEmpty ? '0 reads' : reads.join('/'));
  if (metrics.evictions > 0) {
    parts.add(
      '${metrics.evictions} '
      '${metrics.evictions == 1 ? 'eviction' : 'evictions'}',
    );
  }
  if (metrics.invalidations > 0) {
    parts.add(
      '${metrics.invalidations} '
      '${metrics.invalidations == 1 ? 'invalidation' : 'invalidations'}',
    );
  }
  if (metrics.activeSlots > 0) {
    parts.add(
      '${metrics.activeSlots} '
      '${metrics.activeSlots == 1 ? 'slot' : 'slots'}',
    );
  }
  if (metrics.pinnedSlots > 0) {
    parts.add('${metrics.pinnedSlots} pinned');
  }
  if (metrics.staleSlots > 0) {
    parts.add('${metrics.staleSlots} stale');
  }
  if (metrics.activeBytes > 0) {
    parts.add(_formatNativeBytes(metrics.activeBytes));
  }
  return parts.join(', ');
}

String _formatTokenLookupCache(
  AqliEdgeTokenLookupCacheMetrics metrics,
  String raw,
) {
  if (!metrics.hasAny) {
    return visibleNativeText(raw);
  }
  final parts = <String>[];
  final lookups = <String>[];
  if (metrics.hits > 0) {
    lookups.add('${metrics.hits} ${metrics.hits == 1 ? 'hit' : 'hits'}');
  }
  if (metrics.misses > 0) {
    lookups.add('${metrics.misses} ${metrics.misses == 1 ? 'miss' : 'misses'}');
  }
  parts.add(lookups.isEmpty ? '0 lookups' : lookups.join('/'));
  if (metrics.stores > 0) {
    parts.add('${metrics.stores} ${metrics.stores == 1 ? 'store' : 'stores'}');
  }
  if (metrics.evictions > 0) {
    parts.add(
      '${metrics.evictions} '
      '${metrics.evictions == 1 ? 'eviction' : 'evictions'}',
    );
  }
  if (metrics.activeSlots > 0) {
    parts.add(
      '${metrics.activeSlots} '
      '${metrics.activeSlots == 1 ? 'slot' : 'slots'}',
    );
  }
  return parts.join(', ');
}

String _formatTokenizerIndexCache(
  AqliEdgeTokenizerIndexCacheMetrics metrics,
  String raw,
) {
  if (!metrics.hasAny) {
    return visibleNativeText(raw);
  }
  final parts = <String>[];
  final lookups = <String>[];
  if (metrics.hits > 0) {
    lookups.add('${metrics.hits} ${metrics.hits == 1 ? 'hit' : 'hits'}');
  }
  if (metrics.misses > 0) {
    lookups.add('${metrics.misses} ${metrics.misses == 1 ? 'miss' : 'misses'}');
  }
  parts.add(lookups.isEmpty ? '0 lookups' : lookups.join('/'));
  if (metrics.builds > 0) {
    parts.add('${metrics.builds} ${metrics.builds == 1 ? 'build' : 'builds'}');
  }
  if (metrics.evictions > 0) {
    parts.add(
      '${metrics.evictions} '
      '${metrics.evictions == 1 ? 'eviction' : 'evictions'}',
    );
  }
  if (metrics.activeSlots > 0) {
    parts.add(
      '${metrics.activeSlots} '
      '${metrics.activeSlots == 1 ? 'slot' : 'slots'}',
    );
  }
  if (metrics.activeEntries > 0) {
    parts.add(
      '${metrics.activeEntries} '
      '${metrics.activeEntries == 1 ? 'entry' : 'entries'}',
    );
  }
  if (metrics.truncatedSlots > 0) {
    parts.add(
      '${metrics.truncatedSlots} '
      '${metrics.truncatedSlots == 1 ? 'truncated index' : 'truncated indexes'}',
    );
  }
  return parts.join(', ');
}

String _formatNativeBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kib = bytes / 1024;
  if (kib < 1024) {
    return '${kib.toStringAsFixed(1)} KiB';
  }
  final mib = kib / 1024;
  if (mib < 1024) {
    return '${mib.toStringAsFixed(1)} MiB';
  }
  final gib = mib / 1024;
  return '${gib.toStringAsFixed(1)} GiB';
}

String _formatNativeDuration(num millis) {
  final value = millis.toDouble();
  if (value < 1000) {
    final milliseconds = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
    return '$milliseconds ms';
  }
  final seconds = value / 1000;
  if (seconds < 60) {
    return '${seconds.toStringAsFixed(2)} s';
  }
  final minutes = seconds / 60;
  return '${minutes.toStringAsFixed(2)} min';
}
