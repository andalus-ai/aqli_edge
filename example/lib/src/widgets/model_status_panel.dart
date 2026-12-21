import 'package:flutter/material.dart';

import '../models/example_models.dart';
import 'info_row.dart';
import 'stacked_controls.dart';

/// Shows model selection, cache, native readiness, and adapter diagnostics.
class ModelStatusPanel extends StatelessWidget {
  const ModelStatusPanel({
    required this.modelSource,
    required this.modelLabel,
    required this.modelLifecycleSummary,
    required this.modelPathReadiness,
    required this.runTargetSummary,
    required this.runPreflightSummary,
    required this.localModelImportDetails,
    this.localImportCacheStatus,
    required this.modelLibraryStatus,
    required this.currentModelLibraryStatus,
    this.currentModelLibraryCompatibility,
    this.edgeModelDirectoryStatus = 'Not configured',
    this.edgeModelDirectoryScanStatus = 'Not configured',
    this.edgeModelDirectoryScanDetails,
    this.edgeModelDirectoryScannedAt,
    required this.remoteCacheStatus,
    required this.tokenizerImportStatus,
    required this.nativeFormatReadiness,
    required this.nativeFormatNextStep,
    required this.probingModel,
    required this.modelProbeSummary,
    required this.warmingModel,
    required this.warmModelStatus,
    this.directFfiCacheStatus,
    required this.showAdapterDiagnostics,
    required this.adapterSummary,
    required this.modelSegmentSummary,
    required this.decodePlanSummary,
    required this.adapterChecksSummary,
    required this.adapterNextStep,
    super.key,
  });

  final ModelSource modelSource;
  final String? modelLabel;
  final String modelLifecycleSummary;
  final String modelPathReadiness;
  final String runTargetSummary;
  final String runPreflightSummary;
  final String? localModelImportDetails;
  final String? localImportCacheStatus;
  final String modelLibraryStatus;
  final String currentModelLibraryStatus;
  final String? currentModelLibraryCompatibility;
  final String edgeModelDirectoryStatus;
  final String edgeModelDirectoryScanStatus;
  final String? edgeModelDirectoryScanDetails;
  final String? edgeModelDirectoryScannedAt;
  final String remoteCacheStatus;
  final String tokenizerImportStatus;
  final String nativeFormatReadiness;
  final String nativeFormatNextStep;
  final bool probingModel;
  final String modelProbeSummary;
  final bool warmingModel;
  final String warmModelStatus;
  final String? directFfiCacheStatus;
  final bool showAdapterDiagnostics;
  final String adapterSummary;
  final String modelSegmentSummary;
  final String decodePlanSummary;
  final String adapterChecksSummary;
  final String adapterNextStep;

  @override
  Widget build(BuildContext context) {
    return StackedControls(
      children: [
        InfoRow(label: 'Selected', value: modelLabel ?? 'None'),
        InfoRow(label: 'State', value: modelLifecycleSummary),
        InfoRow(label: 'Path', value: modelPathReadiness),
        InfoRow(label: 'Run target', value: runTargetSummary),
        InfoRow(label: 'Run preflight', value: runPreflightSummary),
        if (localModelImportDetails != null)
          InfoRow(label: 'Import', value: localModelImportDetails!),
        if (localImportCacheStatus != null)
          InfoRow(label: 'Import cache', value: localImportCacheStatus!),
        InfoRow(label: 'Library', value: modelLibraryStatus),
        InfoRow(label: 'Saved current', value: currentModelLibraryStatus),
        if (currentModelLibraryCompatibility != null)
          InfoRow(
            label: 'Saved compatibility',
            value: currentModelLibraryCompatibility!,
          ),
        InfoRow(label: 'Edge dir', value: edgeModelDirectoryStatus),
        InfoRow(label: 'Edge scan', value: edgeModelDirectoryScanStatus),
        if (edgeModelDirectoryScannedAt != null)
          InfoRow(
            label: 'Edge scanned at',
            value: edgeModelDirectoryScannedAt!,
          ),
        if (edgeModelDirectoryScanDetails != null)
          InfoRow(
            label: 'Edge scan details',
            value: edgeModelDirectoryScanDetails!,
          ),
        if (modelSource != ModelSource.local) ...[
          InfoRow(label: 'Remote cache', value: remoteCacheStatus),
          InfoRow(label: 'Tokenizer', value: tokenizerImportStatus),
        ],
        InfoRow(label: 'Native operation', value: nativeFormatReadiness),
        InfoRow(label: 'Native next', value: nativeFormatNextStep),
        if (probingModel) const LinearProgressIndicator(),
        InfoRow(label: 'Readiness', value: modelProbeSummary),
        if (warmingModel) const LinearProgressIndicator(),
        InfoRow(label: 'Warm cache', value: warmModelStatus),
        if (directFfiCacheStatus != null)
          InfoRow(label: 'Direct FFI', value: directFfiCacheStatus!),
        if (showAdapterDiagnostics) ...[
          InfoRow(label: 'Adapter', value: adapterSummary),
          InfoRow(label: 'Segments', value: modelSegmentSummary),
          InfoRow(label: 'Decode', value: decodePlanSummary),
          InfoRow(label: 'Checks', value: adapterChecksSummary),
          InfoRow(label: 'Next', value: adapterNextStep),
        ],
      ],
    );
  }
}
