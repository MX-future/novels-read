import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/book.dart';

/// 阅读进度存储(基于 SharedPreferences)。
class ProgressStore {
  static const _key = 'reading_progress_v1';

  static Future<Map<String, ReadingProgress>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) =>
          MapEntry(k, ReadingProgress.fromJson(v as Map<String, dynamic>)));
    } catch (_) {
      return {};
    }
  }

  static Future<ReadingProgress> load(String bookId) async {
    final all = await loadAll();
    return all[bookId] ?? ReadingProgress.empty;
  }

  /// 保存进度。未显式带 [ReadingProgress.lastReadAt] 时自动打上当前时间,
  /// 让书架能按「最近阅读」排序(所有调用点无需各自处理时间戳)。
  static Future<void> save(String bookId, ReadingProgress progress) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadAll();
    all[bookId] = progress.lastReadAt == null
        ? progress.copyWith(
            lastReadAt: DateTime.now().millisecondsSinceEpoch,
          )
        : progress;
    await prefs.setString(
      _key,
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  static Future<void> clear(String bookId) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadAll();
    all.remove(bookId);
    await prefs.setString(
      _key,
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }
}
