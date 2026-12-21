const String redactedSecretPlaceholder = '[redacted]';

const String _secretKeyNamePattern =
    r'(?:'
    r'(?:hf|hugging[-_ ]?face|huggingfacehub|hugging[-_ ]?face[-_ ]?hub)'
    r'[-_ ]?(?:api[-_ ]?)?(?:access[-_ ]?)?token'
    r'|kaggle[-_ ]?(?:credentials?|json|key|username)'
    r'|(?:hf[-_ ]?)?(?:access[-_ ]?|refresh[-_ ]?|id[-_ ]?)?token'
    r'|api[-_ ]?key'
    r'|password'
    r'|secret'
    r'|credentials?'
    r')';

String redactDiagnosticText(String text) {
  var redacted = text;
  redacted = redacted.replaceAllMapped(
    RegExp(
      r'\b(authorization\s*[:=]\s*)(bearer|basic)\s+([^\s,;]+)',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}${match.group(2)} $redactedSecretPlaceholder',
  );
  redacted = redacted.replaceAllMapped(
    RegExp(
      r'\b(bearer\s+)(hf_[A-Za-z0-9._-]{8,}|[A-Za-z0-9._~+/=-]{16,})',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}$redactedSecretPlaceholder',
  );
  redacted = redacted.replaceAllMapped(
    RegExp(
      r'\b((?:https?|wss?)://)([^/\s:@]+):([^@\s/]+)@',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}$redactedSecretPlaceholder@',
  );
  redacted = redacted.replaceAllMapped(
    RegExp(
      '(^|[\\s,;])'
      '((?:$_secretKeyNamePattern)\\s*[:=]\\s*)'
      '(\\{[^\\r\\n]*\\}|"[^"\\r\\n]*"|[^\\s,;]+)',
      caseSensitive: false,
      multiLine: true,
    ),
    (match) => '${match.group(1)}${match.group(2)}$redactedSecretPlaceholder',
  );
  redacted = redacted.replaceAllMapped(
    RegExp(
      r'([?&](?:access_token|refresh_token|id_token|token|api_key|password|secret)=)([^&\s]+)',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}$redactedSecretPlaceholder',
  );
  redacted = redacted.replaceAllMapped(
    RegExp(r'\bhf_[A-Za-z0-9._-]{8,}\b'),
    (_) => redactedSecretPlaceholder,
  );
  return redacted;
}
