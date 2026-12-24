import 'dart:async';

import 'package:dompetku/data/items.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_items.dart';

/// Font aplikasi dimuat sebelum test berjalan, supaya ukurannya sama dengan di
/// HP dan tidak ada yang berubah di tengah test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Items.store = MemoryItems();
  GoogleFonts.config.allowRuntimeFetching = false;
  for (final w in const [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
  ]) {
    GoogleFonts.plusJakartaSans(fontWeight: w);
  }
  await GoogleFonts.pendingFonts();
  await testMain();
}
