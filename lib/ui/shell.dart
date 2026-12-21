import 'dart:async';

import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import 'add_sheet.dart';
import 'analytics_screen.dart';
import 'audit_screen.dart';
import 'components.dart';
import 'home_screen.dart';
import 'insight_screen.dart';
import 'obligations_ui.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  StreamSubscription<Uri?>? _widgetSub;
  StreamSubscription<String>? _notifSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Dibuka dari tombol "+" di widget?
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_handleWidgetUri);
    _widgetSub = HomeWidget.widgetClicked.listen(_handleWidgetUri);
    context.read<AppState>()
      ..checkWidget()
      ..checkUpdate() // maks. sekali per 6 jam
      ..refreshShared();
    // Dibuka dari notifikasi "Gaji tercatat"?
    NotificationService.launchedTxnId().then(_openTxn);
    _notifSub = NotificationService.taps.stream.listen(_openTxn);
  }

  Future<void> _openTxn(String? id) async {
    if (id == null || !mounted) return;
    if (id == 'obl') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ObligationsScreen()),
          );
        }
      });
      return;
    }
    final st = context.read<AppState>();
    await st.reload();
    final t = st.txns.where((x) => x.id == id).firstOrNull;
    if (t == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showEditSheet(context, t);
    });
  }

  void _handleWidgetUri(Uri? uri) {
    if (uri == null || !mounted) return;
    if (uri.host == 'add') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showAddSheet(context);
      });
    } else if (uri.host == 'audit') {
      setState(() => tab = 1);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Data bisa bertambah dari widget saat app di background.
    final st = context.read<AppState>();
    if (state == AppLifecycleState.resumed) {
      st.reload().then((_) => st.sync(full: true));
      st.checkWidget();
      st.checkUpdate();
    } else if (state == AppLifecycleState.paused) {
      st.onPaused();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _widgetSub?.cancel();
    _notifSub?.cancel();
    super.dispose();
  }

  void goTo(int i) => setState(() => tab = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(goTo: goTo),
      const AuditScreen(),
      const AnalyticsScreen(),
      const InsightScreen(),
    ];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: C.bg,
      ),
      child: Scaffold(
        backgroundColor: C.bg,
        extendBody: true,
        body: AuroraBackground(
          colors: const [
            [C.lime, C.lavender],
            [C.mint, C.coral],
            [C.sky, C.lime],
            [C.lavender, C.peach],
          ][tab],
          child: SafeArea(
            bottom: false,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.02), end: Offset.zero)
                      .animate(a),
                  child: c,
                ),
              ),
              child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]),
            ),
          ),
        ),
        bottomNavigationBar: _NavBar(
          index: tab,
          onTap: (i) {
            HapticFeedback.selectionClick();
            setState(() => tab = i);
          },
          onAdd: () => showAddSheet(context),
        ),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;
  const _NavBar({required this.index, required this.onTap, required this.onAdd});

  static const items = [
    (Icons.space_dashboard_rounded, 'Beranda'),
    (Icons.calendar_month_rounded, 'Audit'),
    (Icons.insights_rounded, 'Analisis'),
    (Icons.auto_awesome_rounded, 'Saran'),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(children: [
            Expanded(
              child: Glass(
                padding: const EdgeInsets.all(6),
                child: Row(children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: 52,
                          decoration: BoxDecoration(
                            color: index == i ? C.text : Colors.transparent,
                            borderRadius: BorderRadius.circular(26),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(items[i].$1,
                                  size: 21,
                                  color: index == i ? Colors.black : C.muted),
                              if (index == i)
                                Text(items[i].$2,
                                    style: T.label(10, color: Colors.black)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Pressable(
              onTap: onAdd,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: C.lime,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: C.lime.withValues(alpha: 0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 6)),
                  ],
                ),
                child: const Icon(Icons.add_rounded, size: 32, color: Colors.black),
              ),
            ),
          ]),
        ),
      );
}
