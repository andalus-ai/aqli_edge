import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingController testTextController({String? text}) {
  final controller = TextEditingController(text: text);
  addTearDown(controller.dispose);
  return controller;
}

ScrollController testScrollController() {
  final controller = ScrollController();
  addTearDown(controller.dispose);
  return controller;
}

void noopCallback() {}

void ignoreString(String _) {}

T singleWidget<T extends Widget>(Finder finder) {
  final widgets = finder.evaluate().map((element) => element.widget);
  return widgets.whereType<T>().single;
}

bool outlinedButtonEnabled(String label) {
  final finder = find.widgetWithText(OutlinedButton, label);
  return singleWidget<OutlinedButton>(finder).onPressed != null;
}

bool filledButtonEnabled(String label) {
  final finder = find.widgetWithText(FilledButton, label);
  return singleWidget<FilledButton>(finder).onPressed != null;
}

List<String> tooltipMessages() {
  return find
      .byType(Tooltip)
      .evaluate()
      .map((element) => element.widget)
      .whereType<Tooltip>()
      .map((tooltip) => tooltip.message)
      .whereType<String>()
      .toList(growable: false);
}
