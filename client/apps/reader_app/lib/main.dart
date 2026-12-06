import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';

void main() {
  runApp(
    const ProviderScope(
      child: LegadoApp(),
    ),
  );
}
