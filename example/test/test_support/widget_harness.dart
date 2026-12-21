import 'package:flutter/material.dart';

class WidgetHarness extends StatelessWidget {
  const WidgetHarness({
    required this.child,
    this.scrollable = false,
    super.key,
  });

  final Widget child;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: scrollable ? SingleChildScrollView(child: child) : child,
      ),
    );
  }
}
