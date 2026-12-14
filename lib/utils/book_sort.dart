import '../models/book.dart';

/// 书架排序:最近阅读的排最前(阅读时间倒序),
/// 从未读过的/旧存档没有时间戳的保持传入顺序排在后面(默认按书名)。
///
/// 纯函数,便于单测。返回新列表,不改动入参。
List<BookMeta> sortByRecentRead(
  List<BookMeta> books,
  Map<String, ReadingProgress> progress,
) {
  int? stampOf(BookMeta b) => progress[b.id]?.lastReadAt;

  final read = <BookMeta>[];
  final unread = <BookMeta>[];
  for (final b in books) {
    (stampOf(b) != null ? read : unread).add(b);
  }

  // 阅读时间相同的(极少数同毫秒)用书名兜底,保证排序稳定
  read.sort((a, b) {
    final sa = stampOf(a)!;
    final sb = stampOf(b)!;
    final byTime = sb.compareTo(sa);
    return byTime != 0 ? byTime : a.title.compareTo(b.title);
  });

  return [...read, ...unread];
}
