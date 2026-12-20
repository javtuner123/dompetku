"""Buat lib/data/holidays_fallback.dart dari kalender libur Indonesia publik
milik Google. Cadangan bawaan bila kalender tidak bisa diunduh dari HP.

Jalankan setahun sekali (mis. setelah SKB libur tahun depan terbit), lalu build:
    python tool/gen_holidays.py
"""
import datetime as dt
import pathlib
import re
import urllib.request

URL = ("https://calendar.google.com/calendar/ical/"
       "id.indonesian%23holiday%40group.v.calendar.google.com/public/basic.ics")
OUT = pathlib.Path(__file__).resolve().parent.parent / "lib/data/holidays_fallback.dart"


def parse(ics: str):
    """Sama dengan HolidayService.parseIcs di Dart."""
    ics = ics.replace("\r\n", "\n").replace("\n ", "")
    out = {}
    for ev in re.findall(r"BEGIN:VEVENT(.*?)END:VEVENT", ics, re.S):
        def get(key):
            m = re.search(rf"^{key}[^:\n]*:(.*)$", ev, re.M)
            return m.group(1).strip() if m else ""
        if not get("DESCRIPTION").lower().startswith("hari libur nasional"):
            continue  # "Perayaan" bukan hari libur
        name = get("SUMMARY").replace("\\,", ",")
        start = dt.datetime.strptime(get("DTSTART")[:8], "%Y%m%d").date()
        end_raw = get("DTEND")[:8]
        end = dt.datetime.strptime(end_raw, "%Y%m%d").date() if end_raw else start + dt.timedelta(1)
        cuti = "cuti bersama" in name.lower() or "joint holiday" in name.lower()
        d = start
        while d < end and (d - start).days < 14:
            key = d.strftime("%Y%m%d")
            # Libur resmi menang atas cuti bersama di hari yang sama.
            if key not in out or out[key][0] == "c":
                out[key] = ("c" if cuti else "n", name)
            d += dt.timedelta(1)
    return out


def main():
    ics = urllib.request.urlopen(URL, timeout=30).read().decode("utf-8")
    year = dt.date.today().year
    days = {k: v for k, v in parse(ics).items() if year - 1 <= int(k[:4]) <= year + 2}
    lines = [
        "// GENERATED oleh tool/gen_holidays.py -- jangan diedit manual.",
        f"// Sumber: kalender libur Indonesia Google, diambil {dt.date.today()}.",
        "// n = libur nasional, c = cuti bersama.",
        "const holidaysFallback = <String, (String, String)>{",
    ]
    for k in sorted(days):
        t, name = days[k]
        lines.append(f"  '{k}': ('{t}', '{name.replace(chr(39), chr(92) + chr(39))}'),")
    lines.append("};")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"OK: {len(days)} hari libur -> {OUT}")


if __name__ == "__main__":
    main()
