import '../services/support_bundle_preview.dart';

class SupportBundlePreviewDialogModel {
  const SupportBundlePreviewDialogModel({
    required this.document,
    required this.summary,
  });

  factory SupportBundlePreviewDialogModel.fromText(String bundleText) {
    final document = SupportBundlePreviewDocument.fromText(bundleText);
    return SupportBundlePreviewDialogModel(
      document: document,
      summary: SupportBundlePreviewSummary.fromDocument(bundleText, document),
    );
  }

  final SupportBundlePreviewDocument document;
  final SupportBundlePreviewSummary summary;

  List<SupportBundlePreviewSection> get sections => document.sections;

  bool get hasSections => sections.isNotEmpty;

  SupportBundlePreviewSection? get triageSection => sectionNamed('Triage');

  SupportBundlePreviewSection? sectionNamed(String title) {
    return document.sectionNamed(title);
  }
}
