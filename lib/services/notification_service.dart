import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../data/settings_store.dart';

/// Reminder harian "sudah catat hari ini?"
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _dailyId = 1001;
  static const _salaryId = 1002;
  static const _oblDueId = 1003;
  static const _oblPaidId = 1004;
  static const _updateId = 1005;

  /// ID transaksi dari notifikasi yang diketuk (mis. "Gaji tercatat").
  static final taps = StreamController<String>.broadcast();

  static Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final p = r.payload;
        if (p == 'obl') {
          taps.add('obl');
        } else if (p != null && p.startsWith('txn:')) {
          taps.add(p.substring(4));
        }
      },
    );
    _ready = true;
  }

  static Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Bila app dibuka dengan mengetuk notifikasi: ID transaksinya.
  static Future<String?> launchedTxnId() async {
    await init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    final p = d?.notificationResponse?.payload;
    if (d?.didNotificationLaunchApp != true || p == null) return null;
    if (p == 'obl') return 'obl';
    if (!p.startsWith('txn:')) return null;
    return p.substring(4);
  }

  static Future<void> salaryRecorded(Txn t) async {
    await init();
    await _plugin.show(
      id: _salaryId,
      title: 'Gaji tercatat',
      // Ikuti mode privasi: jangan tampilkan nominal di notifikasi.
      // Nominal tidak pernah ditampilkan di notifikasi (bisa terlihat orang lain).
      body: 'Pemasukan gaji bulan ini sudah dicatat. Ketuk untuk cek atau ubah nominalnya.',
      payload: 'txn:${t.id}',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'salary',
          'Gaji otomatis',
          channelDescription: 'Pemberitahuan saat gaji dicatat otomatis',
          importance: Importance.defaultImportance,
          color: Color(0xFFCBD89F),
        ),
      ),
    );
  }

  static const _oblDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'obligations',
      'Cicilan & kewajiban',
      channelDescription: 'Pengingat jatuh tempo & autodebet cicilan',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFFCBD89F),
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Pengingat jatuh tempo. Nominal tidak pernah ditampilkan.
  static Future<void> obligationDue(String title, String body) async {
    await init();
    await _plugin.show(
      id: _oblDueId,
      title: title,
      body: body,
      payload: 'obl',
      notificationDetails: _oblDetails,
    );
  }

  static Future<void> obligationPaid(int n) async {
    await init();
    await _plugin.show(
      id: _oblPaidId,
      title: n == 1 ? 'Cicilan autodebet tercatat' : '$n cicilan autodebet tercatat',
      body: 'Pembayaran sudah dicatat sebagai pengeluaran. Ketuk untuk cek.',
      payload: 'obl',
      notificationDetails: _oblDetails,
    );
  }

  static Future<void> updateAvailable(String version, int build) async {
    await init();
    await _plugin.show(
      id: _updateId,
      title: 'Dompetku versi baru tersedia',
      body: 'Versi $version (build $build) siap dipasang. Ketuk lalu pilih Perbarui di Beranda.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'app_update',
          'Update aplikasi',
          channelDescription: 'Pemberitahuan saat ada versi baru Dompetku',
          importance: Importance.high,
          priority: Priority.high,
          color: Color(0xFFCBD89F),
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  static Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  static Future<void> schedule(AppSettings s) async {
    await init();
    await _plugin.cancel(id: _dailyId);
    if (!s.reminderOn) return;

    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(tz.local, now.year, now.month, now.day,
        s.reminderHour, s.reminderMinute);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));

    await _plugin.zonedSchedule(
      id: _dailyId,
      title: 'Audit harian',
      body: 'Sudah catat semua pengeluaran hari ini? Cek sisa batas amanmu.',
      scheduledDate: at,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reminder',
          'Reminder harian',
          channelDescription: 'Pengingat untuk mencatat & mengaudit pengeluaran',
          importance: Importance.high,
          priority: Priority.high,
          color: Color(0xFFCBD89F),
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
