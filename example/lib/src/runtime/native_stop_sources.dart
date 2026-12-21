String formatNativeStopSource(String source) {
  final parts = source
      .split('+')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .map(_formatNativeStopSourcePart)
      .toList(growable: false);
  return parts.join(', ');
}

String nativeStopSourceSuffix(String source) {
  final formatted = formatNativeStopSource(source);
  return formatted.isEmpty ? '' : ' ($formatted)';
}

String _formatNativeStopSourcePart(String source) {
  return switch (source) {
    'generation-config' => 'generation config',
    'tokenizer-vocab' => 'tokenizer vocab',
    'tokenizer-specials' => 'tokenizer specials',
    _ => source.replaceAll('-', ' '),
  };
}
