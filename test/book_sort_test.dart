import 'package:flutter_test/flutter_test.dart';

import 'package:novel_reader/models/book.dart';
import 'package:novel_reader/utils/book_sort.dart';

BookMeta _meta(String id, String title) => BookMeta(
      id: id,
      title: title,
      author: '作者',
      coverPath: null,
      chapterCount: 10,
      sourcePath: '/tmp/$id.epub',
    );

void main() {
  group('sortByRecentRead', () {
    test('最近阅读排最前,按时间倒序', () {
      final books = [_meta('a', 'A 书'), _meta('b', 'B 书'), _meta('c', 'C 书')];
      final progress = {
        'a': const ReadingProgress(chapterIndex: 1, pageIndex: 1, lastReadAt: 1000),
        'b': const ReadingProgress(chapterIndex: 1, pageIndex: 1, lastReadAt: 3000),
        'c': const ReadingProgress(chapterIndex: 1, pageIndex: 1, lastReadAt: 2000),
      };

      final sorted = sortByRecentRead(books, progress);
      expect(sorted.map((b) => b.id).toList(), ['b', 'c', 'a']);
    });

    test('未读(无时间戳)的排在已读之后,并保持原顺序', () {
      final books = [
        _meta('x', 'X 书'),
        _meta('a', 'A 书'),
        _meta('y', 'Y 书'),
        _meta('b', 'B 书'),
      ];
      final progress = {
        'a': const ReadingProgress(chapterIndex: 2, pageIndex: 3, lastReadAt: 100),
        'b': const ReadingProgress(chapterIndex: 2, pageIndex: 3, lastReadAt: 200),
        // 旧存档:有进度但没时间戳 → 视为未读
        'x': const ReadingProgress(chapterIndex: 5, pageIndex: 1),
      };

      final sorted = sortByRecentRead(books, progress);
      expect(sorted.map((b) => b.id).toList(), ['b', 'a', 'x', 'y']);
    });

    test('有进度但无时间戳的旧存档排在未读之前', () {
      final books = [
        _meta('n1', '新书 1'),
        _meta('old', '老书'),
        _meta('n2', '新书 2'),
        _meta('recent', '刚读的'),
      ];
      final progress = {
        'old': const ReadingProgress(chapterIndex: 88, pageIndex: 2),
        'recent': const ReadingProgress(chapterIndex: 1, pageIndex: 0, lastReadAt: 500),
        // 打开过但没翻页 → 归入未读
        'n1': const ReadingProgress(chapterIndex: 0, pageIndex: 0),
      };

      final sorted = sortByRecentRead(books, progress);
      expect(sorted.map((b) => b.id).toList(), ['recent', 'old', 'n1', 'n2']);
    });

    test('无任何进度时顺序不变', () {
      final books = [_meta('a', 'A'), _meta('b', 'B')];
      final sorted = sortByRecentRead(books, const {});
      expect(sorted.map((b) => b.id).toList(), ['a', 'b']);
    });

    test('不改动入参列表', () {
      final books = [_meta('a', 'A'), _meta('b', 'B')];
      final progress = {
        'b': const ReadingProgress(chapterIndex: 1, pageIndex: 1, lastReadAt: 9),
      };
      final sorted = sortByRecentRead(books, progress);
      expect(identical(sorted, books), isFalse);
      expect(books.map((b) => b.id).toList(), ['a', 'b']);
    });

    test('时间戳相同时按书名兜底,排序稳定', () {
      final books = [_meta('b', 'B 书'), _meta('a', 'A 书')];
      final progress = {
        'a': const ReadingProgress(chapterIndex: 1, pageIndex: 1, lastReadAt: 500),
        'b': const ReadingProgress(chapterIndex: 1, pageIndex: 1, lastReadAt: 500),
      };
      final sorted = sortByRecentRead(books, progress);
      expect(sorted.map((b) => b.id).toList(), ['a', 'b']);
    });

    test('空书架安全', () {
      expect(sortByRecentRead(const [], const {}), isEmpty);
    });
  });
}
