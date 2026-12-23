import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:intl/date_symbol_data_local.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'services/lock_service.dart';
import 'services/notification_service.dart';
import 'services/widget_service.dart';
import 'state/app_state.dart';
import 'ui/auth_screen.dart';
import 'ui/lock_screen.dart';
import 'ui/onboarding.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Font ikut di dalam aplikasi, tidak diunduh dari server Google.
  GoogleFonts.config.allowRuntimeFetching = false;
  await initializeDateFormatting('id_ID');

  final state = AppState();
  await state.load();

  // Native sudah memasang FLAG_SECURE sejak awal; samakan dengan setelan.
  LockService.setSecureScreen(state.secureScreen);

  runApp(ChangeNotifierProvider.value(value: state, child: const DompetkuApp()));
  _postStart(state);
}

Future<void> _postStart(AppState state) async {
  try {
    await WidgetService.registerCallback();
    WidgetService.refresh();
    await WidgetService.saveTheme(state.themeMode, state.themeAccent);
  } catch (e) {
    debugPrint('shortcut init: $e');
  }
  try {
    await NotificationService.init();
    if (state.loggedIn || !state.requiresLogin) {
      await NotificationService.schedule(state.settings);
    }
  } catch (e) {
    debugPrint('notif init: $e');
  }
  state.startAutoSync();
}

class DompetkuApp extends StatefulWidget {
  const DompetkuApp({super.key});
  @override
  State<DompetkuApp> createState() => _DompetkuAppState();
}

class _DompetkuAppState extends State<DompetkuApp> with WidgetsBindingObserver {
  late final AppState _st = context.read<AppState>();
  late (AppMode, AppAccent, bool) _applied;

  @override
  void initState() {
    super.initState();
    _use();
    _st.addListener(_applyTheme);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _st.removeListener(_applyTheme);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _applyTheme();

  void _use() {
    C.palette = Palette.of(_st.themeMode, _st.themeAccent,
        WidgetsBinding.instance.platformDispatcher.platformBrightness);
    _applied = (_st.themeMode, _st.themeAccent, C.palette.isDark);
  }

  /// Warna dibaca dari [C], bukan dari context, jadi semua layar yang
  /// terbuka (termasuk widget `const`) harus digambar ulang.
  void _applyTheme() {
    final old = _applied;
    _use();
    if (old == _applied) return;
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    rebuild(context as Element);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final Widget home;
    if (st.requiresLogin && !st.loggedIn) {
      home = const AuthScreen(key: ValueKey('auth'));
    } else if (!st.onboarded) {
      home = const Onboarding(key: ValueKey('onboarding'));
    } else {
      home = const Shell(key: ValueKey('shell'));
    }
    return MaterialApp(
      title: 'Dompetku',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: home,
      ),
      // Layar kunci di atas Navigator, jadi juga menutupi sheet & dialog.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: (C.palette.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: C.surface,
          systemNavigationBarIconBrightness:
              C.palette.isDark ? Brightness.light : Brightness.dark,
        ),
        child: Stack(children: [
          child!,
          if (st.locked) const Positioned.fill(child: LockScreen()),
        ]),
      ),
    );
  }
}
