class SupportBundlePreviewDocument {
  const SupportBundlePreviewDocument({required this.sections});

  factory SupportBundlePreviewDocument.fromText(String text) {
    final lines = text.split('\n');
    final preambleLines = <String>[];
    final sections = <SupportBundlePreviewSection>[];
    String? currentTitle;
    final currentBody = <String>[];

    void flushSection() {
      final title = currentTitle;
      if (title == null) {
        return;
      }
      sections.add(
        SupportBundlePreviewSection(
          title: title,
          body: currentBody.join('\n').trimRight(),
        ),
      );
      currentBody.clear();
    }

    for (final line in lines) {
      final title = _sectionTitle(line);
      if (title != null) {
        flushSection();
        currentTitle = title;
      } else if (currentTitle == null) {
        preambleLines.add(line);
      } else {
        currentBody.add(line);
      }
    }
    flushSection();

    final preamble = preambleLines.join('\n').trimRight();
    return SupportBundlePreviewDocument(
      sections: [
        if (preamble.isNotEmpty)
          SupportBundlePreviewSection(title: 'Metadata', body: preamble),
        ...sections,
      ],
    );
  }

  final List<SupportBundlePreviewSection> sections;

  SupportBundlePreviewSection? sectionNamed(String title) {
    final target = title.toLowerCase();
    for (final section in sections) {
      if (section.title.toLowerCase() == target) {
        return section;
      }
    }
    return null;
  }
}

class SupportBundlePreviewSection {
  const SupportBundlePreviewSection({required this.title, required this.body});

  final String title;
  final String body;

  String get text {
    return body.isEmpty ? '## $title' : '## $title\n$body';
  }
}

String? _sectionTitle(String line) {
  final trimmed = line.trim();
  if (!trimmed.startsWith('## ')) {
    return null;
  }
  final title = trimmed.substring(3).trim();
  return title.isEmpty ? null : title;
}
