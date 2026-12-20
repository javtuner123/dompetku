import 'package:intl/date_symbol_data_local.dart';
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

class DompetkuApp extends StatelessWidget {
  const DompetkuApp({super.key});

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
      builder: (context, child) => Stack(children: [
        child!,
        if (st.locked) const Positioned.fill(child: LockScreen()),
      ]),
    );
  }
}
