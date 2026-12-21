import 'package:flutter/material.dart';

import '../runtime/run_results.dart';

class GeneratedTokensControl extends StatelessWidget {
  const GeneratedTokensControl({
    required this.maxGeneratedTokens,
    required this.onMaxGeneratedTokensChanged,
    required this.onMaxGeneratedTokensChangeEnd,
    super.key,
  });

  final int maxGeneratedTokens;
  final ValueChanged<int> onMaxGeneratedTokensChanged;
  final ValueChanged<int> onMaxGeneratedTokensChangeEnd;

  @override
  Widget build(BuildContext context) {
    final displayedMaxGeneratedTokens = clampGeneratedTokens(
      maxGeneratedTokens,
    );

    return Row(
      children: [
        const Icon(Icons.auto_awesome),
        const SizedBox(width: 12),
        Expanded(
          child: Slider(
            min: minimumGeneratedTokens.toDouble(),
            max: maximumGeneratedTokens.toDouble(),
            divisions: maximumGeneratedTokens - minimumGeneratedTokens,
            label: '$displayedMaxGeneratedTokens',
            value: displayedMaxGeneratedTokens.toDouble(),
            onChanged: (value) {
              onMaxGeneratedTokensChanged(value.round());
            },
            onChangeEnd: (value) {
              onMaxGeneratedTokensChangeEnd(value.round());
            },
          ),
        ),
        SizedBox(
          width: 36,
          child: Text('$displayedMaxGeneratedTokens', textAlign: TextAlign.end),
        ),
      ],
    );
  }
}
