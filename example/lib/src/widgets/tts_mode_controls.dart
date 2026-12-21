import 'package:flutter/material.dart';

import '../models/example_models.dart';

class TtsModeControls extends StatelessWidget {
  const TtsModeControls({
    required this.ttsOutputMode,
    required this.voiceController,
    required this.cleaningTtsAudioOutputs,
    required this.canCleanTtsAudioOutputs,
    required this.onTtsOutputModeChanged,
    this.ttsPlaybackAudioCacheStatus,
    this.ttsPlaybackAudioCleanupTooltip,
    this.onCleanTtsAudioOutputs,
    super.key,
  });

  final TtsOutputMode ttsOutputMode;
  final TextEditingController voiceController;
  final bool cleaningTtsAudioOutputs;
  final bool canCleanTtsAudioOutputs;
  final String? ttsPlaybackAudioCacheStatus;
  final String? ttsPlaybackAudioCleanupTooltip;
  final ValueChanged<TtsOutputMode> onTtsOutputModeChanged;
  final VoidCallback? onCleanTtsAudioOutputs;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: voiceController,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: 'Voice',
                  helperText: ttsPlaybackAudioCacheStatus,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip:
                  ttsPlaybackAudioCleanupTooltip ??
                  'Clean old TTS playback audio',
              onPressed: cleaningTtsAudioOutputs || !canCleanTtsAudioOutputs
                  ? null
                  : onCleanTtsAudioOutputs,
              icon: Icon(
                cleaningTtsAudioOutputs
                    ? Icons.hourglass_top
                    : Icons.cleaning_services_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SegmentedButton<TtsOutputMode>(
          segments: TtsOutputMode.values
              .map(
                (mode) => ButtonSegment<TtsOutputMode>(
                  value: mode,
                  label: Text(mode.label),
                  icon: Icon(ttsOutputModeIcon(mode)),
                ),
              )
              .toList(),
          selected: {ttsOutputMode},
          onSelectionChanged: (selected) {
            onTtsOutputModeChanged(selected.first);
          },
        ),
      ],
    );
  }
}

IconData ttsOutputModeIcon(TtsOutputMode mode) {
  return switch (mode) {
    TtsOutputMode.play => Icons.play_arrow,
    TtsOutputMode.save => Icons.save,
  };
}
