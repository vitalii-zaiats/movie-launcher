import 'dart:io';

/// The `ls -l` line an FTP client expects from `LIST`.
///
/// There is no standard for this — the protocol says nothing about the format
/// — so every client learned to read Unix `ls` output instead. Which is why a
/// server writes permission bits it does not have and an owner it does not
/// know: the shape is what is parsed, not the contents.
String listingLine(FileSystemEntity entity, {DateTime? now}) {
  final stat = entity.statSync();
  final directory = stat.type == FileSystemEntityType.directory;
  final name = entity.path.split('/').last;

  return '${directory ? 'd' : '-'}rw-r--r--   1 owner group '
      '${stat.size.toString().padLeft(13)} '
      '${_stamp(stat.modified, now ?? DateTime.now())} '
      '$name';
}

/// `Aug 21 22:14` for this year, `Aug 21  2024` for anything older.
///
/// The switch at six months is what `ls` does and what clients parse: a time
/// where a year belongs is read as the wrong date entirely.
String _stamp(DateTime at, DateTime now) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  final month = months[at.month - 1];
  final day = at.day.toString().padLeft(2);
  final recent = now.difference(at).inDays.abs() < 180;

  final tail = recent
      ? '${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')}'
      : ' ${at.year}';

  return '$month $day $tail';
}
