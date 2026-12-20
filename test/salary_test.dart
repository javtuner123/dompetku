import 'package:dompetku/services/salary_service.dart';
import 'package:dompetku/services/holiday_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Kalender 2026: 25 Jan = Minggu, 25 Apr = Sabtu, 25 Des = Jumat,
  // 1 Feb = Minggu, 31 Mei = Minggu.
  test('tanggal persis', () {
    expect(Payday.dateFor(2026, 1, 25, PaydayRule.exact), DateTime(2026, 1, 25));
  });

  test('libur Sabtu & Minggu -> Jumat', () {
    expect(Payday.dateFor(2026, 1, 25, PaydayRule.friday), DateTime(2026, 1, 23)); // Minggu
    expect(Payday.dateFor(2026, 4, 25, PaydayRule.friday), DateTime(2026, 4, 24)); // Sabtu
    expect(Payday.dateFor(2026, 12, 25, PaydayRule.friday), DateTime(2026, 12, 25)); // Jumat
  });

  test('libur Minggu saja -> Sabtu', () {
    expect(Payday.dateFor(2026, 1, 25, PaydayRule.saturday), DateTime(2026, 1, 24)); // Minggu
    expect(Payday.dateFor(2026, 4, 25, PaydayRule.saturday), DateTime(2026, 4, 25)); // Sabtu tetap
  });

  test('tanggal 31 di bulan pendek -> tanggal terakhir', () {
    expect(Payday.dateFor(2026, 2, 31, PaydayRule.exact), DateTime(2026, 2, 28));
    expect(Payday.dateFor(2026, 5, 31, PaydayRule.friday), DateTime(2026, 5, 29)); // 31 Mei Minggu
  });

  test('tanggal 1 jatuh Minggu -> mundur ke bulan sebelumnya', () {
    expect(Payday.dateFor(2026, 2, 1, PaydayRule.friday), DateTime(2026, 1, 30));
    // Gaji Februari sudah jatuh tempo pada 30 Jan.
    final due = Payday.due(
        today: DateTime(2026, 1, 30), day: 1, rule: PaydayRule.friday,
        start: '2026-01-10', last: '');
    expect(due.map((e) => e.$1), ['2026-02']);
  });

  test('hanya gajian SETELAH fitur dinyalakan', () {
    // Dinyalakan 25 Des (hari gajian) -> Des tidak dicatat (mungkin sudah manual).
    final due = Payday.due(
        today: DateTime(2026, 12, 25), day: 25, rule: PaydayRule.exact,
        start: '2026-12-25', last: '');
    expect(due, isEmpty);
    expect(
        Payday.next(today: DateTime(2026, 12, 25), day: 25, rule: PaydayRule.exact,
            start: '2026-12-25').$1,
        DateTime(2027, 1, 25));
  });

  test('tidak dobel & mengejar bulan yang terlewat (maks 3)', () {
    final due = Payday.due(
        today: DateTime(2027, 3, 26), day: 25, rule: PaydayRule.exact,
        start: '2026-12-01', last: '2026-12');
    expect(due.map((e) => e.$1), ['2027-01', '2027-02', '2027-03']);
    final none = Payday.due(
        today: DateTime(2027, 3, 26), day: 25, rule: PaydayRule.exact,
        start: '2026-12-01', last: '2027-03');
    expect(none, isEmpty);
  });

  test('belum jatuh tempo', () {
    final due = Payday.due(
        today: DateTime(2026, 12, 24), day: 25, rule: PaydayRule.exact,
        start: '2026-12-01', last: '');
    expect(due, isEmpty);
  });

  test('ID tetap per user & bulan (anti dobel antar HP)', () {
    expect(SalaryService.txnId('A@x.com', '2026-12'), SalaryService.txnId('a@x.com', '2026-12'));
    expect(SalaryService.txnId('a@x.com', '2026-12'),
        isNot(SalaryService.txnId('a@x.com', '2027-01')));
    expect(SalaryService.txnId('a@x.com', '2026-12'),
        isNot(SalaryService.txnId('b@x.com', '2026-12')));
  });

  group('libur nasional', () {
    const ics = 'BEGIN:VCALENDAR\r\n'
        'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20261224\r\nDTEND;VALUE=DATE:20261225\r\n'
        'DESCRIPTION:Hari libur nasional\\nUntuk menyembunyikan\r\n'
        'SUMMARY:Cuti Bersama Natal (Malam Natal)\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\n'
        'DESCRIPTION:Hari libur nasional\r\nSUMMARY:Hari Raya Natal\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20261231\r\nDTEND;VALUE=DATE:20270101\r\n'
        'DESCRIPTION:Perayaan\r\nSUMMARY:Malam Tahun Baru\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20260321\r\nDTEND;VALUE=DATE:20260323\r\n'
        'DESCRIPTION:Hari libur nasional\r\nSUMMARY:Hari Idul Fitri\r\nEND:VEVENT\r\n'
        'END:VCALENDAR\r\n';
    final h = HolidayService.parseIcs(ics);

    test('baca ICS: libur, cuti bersama, abaikan perayaan, acara multi-hari', () {
      expect(h['20261225']!.name, 'Hari Raya Natal');
      expect(h['20261225']!.cutiBersama, isFalse);
      expect(h['20261224']!.cutiBersama, isTrue);
      expect(h.containsKey('20261231'), isFalse);
      expect(h.containsKey('20260321') && h.containsKey('20260322'), isTrue);
      expect(h.containsKey('20260323'), isFalse); // DTEND eksklusif
    });

    test('Natal 2026 (Jumat): mundur, cuti bersama sesuai pilihan', () {
      final tanpaCuti = holidayCheck(h, cutiBersama: false);
      final denganCuti = holidayCheck(h, cutiBersama: true);
      expect(Payday.dateFor(2026, 12, 25, PaydayRule.friday, isHoliday: tanpaCuti),
          DateTime(2026, 12, 24));
      expect(Payday.dateFor(2026, 12, 25, PaydayRule.friday, isHoliday: denganCuti),
          DateTime(2026, 12, 23));
      // Tanggal persis tidak terpengaruh libur.
      expect(Payday.dateFor(2026, 12, 25, PaydayRule.exact, isHoliday: denganCuti),
          DateTime(2026, 12, 25));
    });

    test('Lebaran 2026 dengan data cadangan bawaan', () async {
      final all = await HolidayService.load();
      final cuti = holidayCheck(all, cutiBersama: true);
      final tanpa = holidayCheck(all, cutiBersama: false);
      // 24 Mar cuti, 23 cuti, 22-21 Idul Fitri, 20 cuti, 19 Nyepi, 18 cuti -> 17 Mar.
      expect(Payday.dateFor(2026, 3, 24, PaydayRule.friday, isHoliday: cuti),
          DateTime(2026, 3, 17));
      expect(Payday.dateFor(2026, 3, 24, PaydayRule.friday, isHoliday: tanpa),
          DateTime(2026, 3, 24));
    });

    test('next() menyebut tanggal asli bila dimajukan', () {
      final (date, nominal) = Payday.next(
          today: DateTime(2026, 12, 20), day: 25, rule: PaydayRule.friday,
          start: '2026-12-01', isHoliday: holidayCheck(h, cutiBersama: false));
      expect(date, DateTime(2026, 12, 24));
      expect(nominal, DateTime(2026, 12, 25));
    });
  });
}
