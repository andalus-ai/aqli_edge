import 'dart:math' as math;

import 'package:flutter/material.dart';

class AdaptiveWorkbench extends StatelessWidget {
  const AdaptiveWorkbench({
    required this.sideSections,
    required this.mainSections,
    super.key,
  });

  final List<Widget> sideSections;
  final List<Widget> mainSections;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 1040) {
            return _StackedWorkbench(
              sections: [...sideSections, ...mainSections],
            );
          }
          return _SplitWorkbench(
            constraints: constraints,
            sideSections: sideSections,
            mainSections: mainSections,
          );
        },
      ),
    );
  }
}

class _StackedWorkbench extends StatelessWidget {
  const _StackedWorkbench({required this.sections});

  final List<Widget> sections;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: _withSectionGaps(sections),
    );
  }
}

class _SplitWorkbench extends StatelessWidget {
  const _SplitWorkbench({
    required this.constraints,
    required this.sideSections,
    required this.mainSections,
  });

  final BoxConstraints constraints;
  final List<Widget> sideSections;
  final List<Widget> mainSections;

  @override
  Widget build(BuildContext context) {
    final sideWidth = math.min(
      460.0,
      math.max(380.0, constraints.maxWidth * 0.36),
    );
    return Row(
      children: [
        SizedBox(
          width: sideWidth,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 20),
            children: _withSectionGaps(sideSections),
          ),
        ),
        VerticalDivider(
          width: 1,
          thickness: 1,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            children: _withSectionGaps(mainSections),
          ),
        ),
      ],
    );
  }
}

List<Widget> _withSectionGaps(List<Widget> sections) {
  final children = <Widget>[];
  for (var index = 0; index < sections.length; index++) {
    if (index > 0) {
      children.add(const SizedBox(height: 22));
    }
    children.add(sections[index]);
  }
  return children;
}
