class Chapter {
  final String title;
  final String content;

  const Chapter({required this.title, required this.content});

  Map<String, dynamic> toJson() => {'title': title, 'content': content};

  factory Chapter.fromJson(Map<String, dynamic> json) => Chapter(
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
      );
}

class Book {
  final String id;
  final String title;
  final String author;
  final String? coverPath;
  final String sourcePath;
  final List<Chapter> chapters;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.coverPath,
    required this.sourcePath,
    required this.chapters,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'coverPath': coverPath,
        'sourcePath': sourcePath,
        'chapters': chapters.map((c) => c.toJson()).toList(),
      };

  factory Book.fromJson(Map<String, dynamic> json) => Book(
        id: json['id'] as String,
        title: json['title'] as String? ?? '未知书名',
        author: json['author'] as String? ?? '未知作者',
        coverPath: json['coverPath'] as String?,
        sourcePath: json['sourcePath'] as String? ?? '',
        chapters: (json['chapters'] as List<dynamic>? ?? const [])
            .map((c) => Chapter.fromJson(c as Map<String, dynamic>))
            .toList(),
      );
}

class BookMeta {
  final String id;
  final String title;
  final String author;
  final String? coverPath;
  final int chapterCount;
  final String sourcePath;

  const BookMeta({
    required this.id,
    required this.title,
    required this.author,
    required this.coverPath,
    required this.chapterCount,
    required this.sourcePath,
  });

  factory BookMeta.fromBook(Book book) => BookMeta(
        id: book.id,
        title: book.title,
        author: book.author,
        coverPath: book.coverPath,
        chapterCount: book.chapters.length,
        sourcePath: book.sourcePath,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'coverPath': coverPath,
        'chapterCount': chapterCount,
        'sourcePath': sourcePath,
      };

  factory BookMeta.fromJson(Map<String, dynamic> json) => BookMeta(
        id: json['id'] as String,
        title: json['title'] as String? ?? '未知书名',
        author: json['author'] as String? ?? '未知作者',
        coverPath: json['coverPath'] as String?,
        chapterCount: json['chapterCount'] as int? ?? 0,
        sourcePath: json['sourcePath'] as String? ?? '',
      );
}

class ReadingProgress {
  final int chapterIndex;
  final int pageIndex;

  /// 最后一次阅读时间(毫秒时间戳),书架按它倒序排出「最近阅读」。
  /// 旧存档没有这个字段 → null,视为未读。
  final int? lastReadAt;

  const ReadingProgress({
    required this.chapterIndex,
    required this.pageIndex,
    this.lastReadAt,
  });

  ReadingProgress copyWith({
    int? chapterIndex,
    int? pageIndex,
    int? lastReadAt,
  }) =>
      ReadingProgress(
        chapterIndex: chapterIndex ?? this.chapterIndex,
        pageIndex: pageIndex ?? this.pageIndex,
        lastReadAt: lastReadAt ?? this.lastReadAt,
      );

  Map<String, dynamic> toJson() => {
        'chapter': chapterIndex,
        'page': pageIndex,
        if (lastReadAt != null) 'lastReadAt': lastReadAt,
      };

  factory ReadingProgress.fromJson(Map<String, dynamic> json) => ReadingProgress(
        chapterIndex: json['chapter'] as int? ?? 0,
        pageIndex: json['page'] as int? ?? 0,
        lastReadAt: json['lastReadAt'] as int?,
      );

  static const empty = ReadingProgress(chapterIndex: 0, pageIndex: 0);
}
