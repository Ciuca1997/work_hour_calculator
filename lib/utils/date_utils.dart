/// Returns a [DateTime] truncated to year/month/day (midnight local time).
DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Returns a [DateTime] truncated to the minute, dropping seconds and below.
DateTime minutePrecision(DateTime dt) =>
    DateTime(dt.year, dt.month, dt.day, dt.hour, dt.minute);

/// Whether [a] and [b] fall on the same calendar day.
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
