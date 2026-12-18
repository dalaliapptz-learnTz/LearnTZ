import 'dart:io';

import 'package:material_ui/material_ui.dart';

Widget buildPlatformFileImage(
  String path, {
  required BoxFit fit,
  required Alignment alignment,
  required ImageErrorWidgetBuilder errorBuilder,
}) {
  return Image.file(
    File(path),
    fit: fit,
    alignment: alignment,
    errorBuilder: errorBuilder,
  );
}
