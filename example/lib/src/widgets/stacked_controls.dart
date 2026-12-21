import 'package:flutter/material.dart';

class StackedControls extends StatelessWidget {
  const StackedControls({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < children.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == children.length - 1 ? 0 : 8,
            ),
            child: children[index],
          ),
      ],
    );
  }
}
