import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/diagnostic_redaction.dart';

void main() {
  group('diagnostic redaction', () {
    test('redacts authorization headers and credential key values', () {
      final redacted = redactDiagnosticText(
        [
          'Authorization: Bearer hf_abcdefghijklmnopqrstuvwxyz',
          'api_key=secret-api-key',
          'password: hunter2',
          'credentials: kaggle-user:kaggle-key',
          'url: https://example.com/model?token=query-secret&file=model.onnx',
        ].join('\n'),
      );

      expect(redacted, isNot(contains('hf_abcdefghijklmnopqrstuvwxyz')));
      expect(redacted, isNot(contains('secret-api-key')));
      expect(redacted, isNot(contains('hunter2')));
      expect(redacted, isNot(contains('kaggle-user:kaggle-key')));
      expect(redacted, isNot(contains('query-secret')));
      expect(
        redacted,
        contains('Authorization: Bearer $redactedSecretPlaceholder'),
      );
      expect(redacted, contains('api_key=$redactedSecretPlaceholder'));
      expect(redacted, contains('password: $redactedSecretPlaceholder'));
      expect(redacted, contains('credentials: $redactedSecretPlaceholder'));
      expect(redacted, contains('token=$redactedSecretPlaceholder'));
    });

    test('redacts provider env vars and URL credentials', () {
      final redacted = redactDiagnosticText(
        [
          'HF_TOKEN=hf_1234567890abcdef',
          'HUGGING_FACE_HUB_TOKEN="hf_abcdefghijklmnop"',
          'HUGGINGFACEHUB_API_TOKEN=hf_qwertyuiopasdfgh',
          'KAGGLE_USERNAME=bhangun',
          'KAGGLE_KEY=kaggle-secret-key',
          'KAGGLE_JSON={"username":"bhangun","key":"secret"}',
          'mirror=https://user:super-secret@huggingface.co/model',
        ].join('\n'),
      );

      expect(redacted, isNot(contains('hf_1234567890abcdef')));
      expect(redacted, isNot(contains('hf_abcdefghijklmnop')));
      expect(redacted, isNot(contains('hf_qwertyuiopasdfgh')));
      expect(redacted, isNot(contains('bhangun')));
      expect(redacted, isNot(contains('kaggle-secret-key')));
      expect(redacted, isNot(contains('"key":"secret"')));
      expect(redacted, isNot(contains('user:super-secret@')));
      expect(redacted, contains('HF_TOKEN=$redactedSecretPlaceholder'));
      expect(
        redacted,
        contains('HUGGING_FACE_HUB_TOKEN=$redactedSecretPlaceholder'),
      );
      expect(
        redacted,
        contains('HUGGINGFACEHUB_API_TOKEN=$redactedSecretPlaceholder'),
      );
      expect(redacted, contains('KAGGLE_USERNAME=$redactedSecretPlaceholder'));
      expect(redacted, contains('KAGGLE_KEY=$redactedSecretPlaceholder'));
      expect(redacted, contains('KAGGLE_JSON=$redactedSecretPlaceholder'));
      expect(
        redacted,
        contains('mirror=https://$redactedSecretPlaceholder@huggingface.co'),
      );
    });

    test('does not redact tokenizer and token metric diagnostics', () {
      final redacted = redactDiagnosticText(
        [
          'promptSeed: 9/16 tokens',
          'tokenizer: ready',
          'tokenId: 1018',
          'generatedTokenCount: 4',
        ].join('\n'),
      );

      expect(redacted, contains('promptSeed: 9/16 tokens'));
      expect(redacted, contains('tokenizer: ready'));
      expect(redacted, contains('tokenId: 1018'));
      expect(redacted, contains('generatedTokenCount: 4'));
    });
  });
}
