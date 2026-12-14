import '../models/book.dart';

/// 书架排序:最近阅读的排最前,和番茄那种一致。
///
/// 分三段:
/// 1. 有时间戳的 → 按阅读时间倒序(真正最近读的在前)
/// 2. 有进度但没时间戳的旧存档 → 算「读过、时间未知」,排在未读之前,
///    组内保持传入顺序(默认书名),等下次打开这本书就会拿到真实时间戳
/// 3. 从未读过的 → 保持传入顺序垫底
///
/// 纯函数,便于单测。返回新列表,不改动入参。
List<BookMeta> sortByRecentRead(
  List<BookMeta> books,
  Map<String, ReadingProgress> progress,
) {
  int? stampOf(BookMeta b) => progress[b.id]?.lastReadAt;

  bool hasProgress(BookMeta b) {
    final p = progress[b.id];
    if (p == null) return false;
    return p.chapterIndex > 0 || p.pageIndex > 0;
  }

  final readAt = <BookMeta>[];
  final readUnknown = <BookMeta>[];
  final unread = <BookMeta>[];
  for (final b in books) {
    if (stampOf(b) != null) {
      readAt.add(b);
    } else if (hasProgress(b)) {
      readUnknown.add(b);
    } else {
      unread.add(b);
    }
  }

  // 阅读时间相同的(极少数同毫秒)用书名兜底,保证排序稳定
  readAt.sort((a, b) {
    final sa = stampOf(a)!;
    final sb = stampOf(b)!;
    final byTime = sb.compareTo(sa);
    return byTime != 0 ? byTime : a.title.compareTo(b.title);
  });

  return [...readAt, ...readUnknown, ...unread];
}
