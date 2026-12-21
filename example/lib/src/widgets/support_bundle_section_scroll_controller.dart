import 'package:flutter/material.dart';

import '../services/support_bundle_preview.dart';

class SupportBundleSectionScrollController {
  SupportBundleSectionScrollController({
    required int sectionCount,
    this.alignment = 0,
    this.duration = const Duration(milliseconds: 180),
    this.curve = Curves.easeOut,
  }) : sectionKeys = [
         for (var index = 0; index < sectionCount; index++) GlobalKey(),
       ];

  factory SupportBundleSectionScrollController.forSections(
    List<SupportBundlePreviewSection> sections,
  ) {
    return SupportBundleSectionScrollController(sectionCount: sections.length);
  }

  final List<GlobalKey> sectionKeys;
  final double alignment;
  final Duration duration;
  final Curve curve;

  void jumpToSection(int index) {
    if (index < 0 || index >= sectionKeys.length) {
      return;
    }
    final context = sectionKeys[index].currentContext;
    if (context == null) {
      return;
    }
    Scrollable.ensureVisible(
      context,
      alignment: alignment,
      duration: duration,
      curve: curve,
    );
  }
}
