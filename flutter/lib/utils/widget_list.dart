import 'package:flutter/widgets.dart';

/// Ensures a [List<Widget>] for MultiChild widgets (Column, Row, etc.).
List<Widget> widgetList(Iterable<Widget> widgets) => widgets.toList();
