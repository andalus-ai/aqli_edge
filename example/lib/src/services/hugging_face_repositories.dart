const Set<String> _huggingFaceRepositoryUrlStopSegments = {
  'blob',
  'datasets',
  'docs',
  'posts',
  'resolve',
  'spaces',
  'tree',
};

const String defaultHuggingFaceModelId =
    'litert-community/functiongemma-270m-ft-mobile-actions';

String effectiveHuggingFaceRepository({
  required String input,
  required String fallback,
}) {
  final repository = normalizeHuggingFaceRepository(input);
  if (repository.isNotEmpty) {
    return repository;
  }
  return normalizeHuggingFaceRepository(fallback);
}

String huggingFaceRepositoryChangeLogLine({
  required String input,
  required String fallback,
}) {
  final repository = normalizeHuggingFaceRepository(input);
  if (repository.isNotEmpty) {
    return 'Repository set to: $repository';
  }
  return 'Repository cleared; using default: '
      '${normalizeHuggingFaceRepository(fallback)}';
}

String normalizeHuggingFaceRepository(String value) {
  final raw = value.trim();
  if (raw.isEmpty) {
    return '';
  }

  final sshRepository = _repositoryFromHuggingFaceGitSsh(raw);
  if (sshRepository != null) {
    return sshRepository;
  }

  final parsed = Uri.tryParse(raw);
  final normalizedUrl = _repositoryFromHuggingFaceUri(parsed);
  if (normalizedUrl != null) {
    return normalizedUrl;
  }

  final lowerRaw = raw.toLowerCase();
  final schemelessParsed =
      lowerRaw.startsWith('huggingface.co/') ||
          lowerRaw.startsWith('www.huggingface.co/') ||
          lowerRaw.startsWith('hf.co/')
      ? Uri.tryParse('https://$raw')
      : null;
  return _repositoryFromHuggingFaceUri(schemelessParsed) ??
      _repositoryFromPlainHuggingFacePath(raw);
}

String? _repositoryFromHuggingFaceGitSsh(String value) {
  final match = RegExp(
    r'^git@(huggingface\.co|hf\.co):([^/]+)/([^/]+?)(?:\.git)?/?$',
    caseSensitive: false,
  ).firstMatch(value);
  if (match == null) {
    return null;
  }
  final owner = match.group(2)?.trim() ?? '';
  final name = match.group(3)?.trim() ?? '';
  if (owner.isEmpty ||
      name.isEmpty ||
      _isStoppedRepositorySegment(owner) ||
      _isStoppedRepositorySegment(name)) {
    return null;
  }
  return '$owner/$name';
}

String? _repositoryFromHuggingFaceUri(Uri? uri) {
  if (uri == null || !uri.hasScheme) {
    return null;
  }
  final host = uri.host.toLowerCase();
  final isHuggingFaceHost =
      host == 'huggingface.co' || host == 'www.huggingface.co';
  final isShortHost = host == 'hf.co' || host == 'www.hf.co';
  if (!isHuggingFaceHost && !isShortHost) {
    return null;
  }

  final pathSegments = uri.pathSegments
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (pathSegments.isEmpty) {
    return null;
  }
  final modelSegments = pathSegments.first == 'models'
      ? pathSegments.skip(1).toList()
      : pathSegments;
  if (modelSegments.length < 2) {
    return null;
  }
  final owner = modelSegments[0];
  final name = modelSegments[1];
  if (_isStoppedRepositorySegment(owner) || _isStoppedRepositorySegment(name)) {
    return null;
  }
  return '$owner/${_stripGitSuffix(name)}';
}

String _repositoryFromPlainHuggingFacePath(String value) {
  final segments = value
      .split('/')
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (segments.isEmpty) {
    return '';
  }
  if (segments.first.toLowerCase() == 'models') {
    segments.removeAt(0);
  }
  if (segments.isEmpty) {
    return '';
  }
  if (segments.length == 1) {
    final single = _stripGitSuffix(segments.single);
    return _isStoppedRepositorySegment(single) ? '' : single;
  }

  final owner = segments[0];
  final name = _stripGitSuffix(segments[1]);
  if (_isStoppedRepositorySegment(owner) || _isStoppedRepositorySegment(name)) {
    return '';
  }
  return '$owner/$name';
}

bool _isStoppedRepositorySegment(String segment) {
  return _huggingFaceRepositoryUrlStopSegments.contains(segment.toLowerCase());
}

String _stripGitSuffix(String value) {
  return value.toLowerCase().endsWith('.git')
      ? value.substring(0, value.length - '.git'.length)
      : value;
}
