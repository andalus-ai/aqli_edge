import 'package:flutter/material.dart';

import '../runtime/native_run_diagnostics.dart';
import 'info_row.dart';
import 'stacked_controls.dart';

class NativeRunDiagnosticsPanel extends StatelessWidget {
  const NativeRunDiagnosticsPanel({required this.diagnostics, super.key});

  final NativeRunDiagnostics diagnostics;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      if (diagnostics.promptSeed.isNotEmpty)
        InfoRow(label: 'Prompt seed', value: diagnostics.promptSeed),
      if (diagnostics.inputPath.isNotEmpty)
        InfoRow(label: 'Input path', value: diagnostics.inputPath),
      if (diagnostics.inputPrompt.isNotEmpty)
        InfoRow(label: 'Input prompt', value: diagnostics.inputPrompt),
      if (diagnostics.inputStatus.isNotEmpty)
        InfoRow(label: 'Input', value: diagnostics.inputStatus),
      if (diagnostics.inputRecovery.isNotEmpty)
        InfoRow(label: 'Input recovery', value: diagnostics.inputRecovery),
      if (diagnostics.promptPreview.isNotEmpty)
        InfoRow(label: 'Prompt', value: diagnostics.promptPreview),
      if (diagnostics.generated.isNotEmpty)
        InfoRow(label: 'Generated', value: diagnostics.generated),
      if (diagnostics.stopTokens.isNotEmpty)
        InfoRow(label: 'Stop tokens', value: diagnostics.stopTokens),
      if (diagnostics.decode.isNotEmpty)
        InfoRow(label: 'Decode', value: diagnostics.decode),
      if (diagnostics.candidates.isNotEmpty)
        _NativeTokenCandidates(candidates: diagnostics.candidates)
      else if (diagnostics.nextCandidates.isNotEmpty)
        InfoRow(label: 'Next tokens', value: diagnostics.nextCandidates),
      if (diagnostics.tokenizer.isNotEmpty)
        InfoRow(label: 'Tokenizer', value: diagnostics.tokenizer),
    ];

    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return StackedControls(children: rows);
  }
}

class _NativeTokenCandidates extends StatelessWidget {
  const _NativeTokenCandidates({required this.candidates});

  final List<NativeTokenCandidate> candidates;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final label = Text('Next tokens', style: labelStyle);
            final chips = _NativeTokenCandidateChips(candidates: candidates);
            if (constraints.maxWidth < 360) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [label, const SizedBox(height: 8), chips],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 112, child: label),
                const SizedBox(width: 12),
                Expanded(child: chips),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NativeTokenCandidateChips extends StatelessWidget {
  const _NativeTokenCandidateChips({required this.candidates});

  final List<NativeTokenCandidate> candidates;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final candidate in candidates)
          _NativeTokenCandidateChip(candidate: candidate),
      ],
    );
  }
}

class _NativeTokenCandidateChip extends StatelessWidget {
  const _NativeTokenCandidateChip({required this.candidate});

  final NativeTokenCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer);
    final logitStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: scheme.onSecondaryContainer.withValues(alpha: 0.72),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${candidate.tokenId}', style: textStyle),
            if (candidate.text.isNotEmpty)
              Text(
                candidate.text,
                style: textStyle,
                overflow: TextOverflow.ellipsis,
              ),
            if (candidate.logit != null)
              Text(candidate.logit!.toStringAsFixed(2), style: logitStyle),
          ],
        ),
      ),
    );
  }
}
