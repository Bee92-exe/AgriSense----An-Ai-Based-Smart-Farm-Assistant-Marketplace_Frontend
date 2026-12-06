import 'package:agrisense/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Guards the "Bangla digits by default" rule. If `intl` ever stops giving the
/// `bn` locale Bengali digits, every price, percentage and date in the app would
/// silently start showing Latin numerals — this test is what catches that.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('bn', null);
    await initializeDateFormatting('en', null);
  });

  final bn = AppFormat('bn');
  final en = AppFormat('en');

  test('bn renders Bengali digits, en renders Latin', () {
    expect(bn.number(1250), '১,২৫০');
    expect(en.number(1250), '1,250');
    expect(bn.usesBanglaDigits, isTrue);
    expect(en.usesBanglaDigits, isFalse);
  });

  test('no Latin digit ever leaks into a bn-formatted string', () {
    final latin = RegExp(r'[0-9]');
    final samples = <String>[
      bn.number(0),
      bn.number(7),
      bn.number(123456),
      bn.number(2.5, decimals: 1),
      bn.percentFromFraction(0.91),
      bn.percentFromFraction(0.7, decimals: 1),
      bn.taka(900),
      bn.shortDate(DateTime(2026, 6, 12)),
      bn.longDate(DateTime(2026, 6, 12)),
      bn.monthName(6),
      bn.weekday(DateTime(2026, 6, 12)),
    ];
    for (final s in samples) {
      expect(latin.hasMatch(s), isFalse, reason: 'Latin digit found in "$s"');
    }
  });

  test('confidence fraction becomes a percentage, not a raw 0-1 number', () {
    // Confidence is stored 0.0-1.0 everywhere; showing "0.91%" would be a
    // silent 100x error, so pin the behaviour.
    expect(bn.percentFromFraction(0.91), '৯১%');
    expect(bn.percentFromFraction(0.65), '৬৫%');
    expect(en.percentFromFraction(0.91), '91%');
    expect(bn.percentFromFraction(0.855, decimals: 1), '৮৫.৫%');
  });

  test('money is integer taka with the taka sign', () {
    expect(bn.taka(900), '৯০০ ৳');
    expect(bn.taka(12500), '১২,৫০০ ৳');
    expect(en.taka(900), '900 ৳');
  });

  test('dates are localised, not ISO', () {
    final d = DateTime(2026, 6, 12);
    expect(bn.shortDate(d), contains('১২'));
    expect(en.shortDate(d), contains('12'));
    expect(bn.shortDate(d), isNot(contains('2026-06-12')));
  });

  test('a UTC instant is rendered in the reader\'s own clock', () {
    // The auction sends `ends_at` as a UTC instant. A window that ends at 15:00
    // in Dhaka is 09:00Z, and the app used to print "09:00" — the six-hour
    // error a vendor reported. Every formatter parses through the same helper,
    // so comparing each entry point against the already-local value is enough.
    final endsAt = DateTime.parse('2026-12-05T09:00:00.000Z');
    expect(endsAt.isUtc, isTrue);

    // Under a UTC runner `local` and `endsAt` carry the same fields, so the
    // comparisons below would hold even if nothing was converted. This one does
    // not: 09:00Z is 15:00 in Dhaka, and printing "09:00" was the bug.
    //
    // CI pins TZ to Asia/Dhaka so this branch always runs there. It is skipped
    // on a machine in another zone rather than failing on a fact about the
    // runner — the other assertions still cover the conversion.
    final offset = endsAt.toLocal().timeZoneOffset;
    if (offset == const Duration(hours: 6)) {
      // This locale renders a twelve-hour clock: 15:00 in Dhaka is 3:00 PM, and
      // the six-hour error printed 9:00 AM. Asserted on the hour alone because
      // the pattern puts a narrow no-break space before the meridiem.
      expect(en.dateTime(endsAt), contains('3:00'));
      expect(en.dateTime(endsAt), isNot(contains('9:00')));
    }

    final local = endsAt.toLocal();
    expect(en.shortDate(endsAt), en.shortDate(local));
    expect(en.longDate(endsAt), en.longDate(local));
    expect(en.dateTime(endsAt), en.dateTime(local));
    expect(en.weekday(endsAt), en.weekday(local));
    expect(en.relative(endsAt), en.relative(local));

    // A fixture that crosses local midnight: 20:30Z is 02:30 the next day in
    // Dhaka, so `longDate` and `weekday` differ between the two clocks. With the
    // same date on both sides those comparisons hold whether or not the
    // formatter converts, which is what the first fixture could not prove.
    final acrossMidnight = DateTime.parse('2026-12-05T20:30:00.000Z');
    final nextDay = acrossMidnight.toLocal();
    expect(en.longDate(acrossMidnight), en.longDate(nextDay));
    expect(en.weekday(acrossMidnight), en.weekday(nextDay));
    if (offset == const Duration(hours: 6)) {
      expect(nextDay.day, isNot(acrossMidnight.day));
    }

    // On a machine that actually has an offset (CI runs in UTC, so this half is
    // skipped there) the printed hour must be the local one, not the UTC one.
    if (local.timeZoneOffset != Duration.zero) {
      expect(en.dateTime(endsAt), isNot(contains('9:00 AM')));
    }
  });
}
