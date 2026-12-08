/// Persistent reader underline highlight and optional note anchored to a
/// chapter's normalized rendered body string offsets `[startOffset, endOffset)`.
class ReadingHighlight {
  const ReadingHighlight({
    required this.id,
    required this.bookId,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.startOffset,
    required this.endOffset,
    required this.selectedText,
    this.note = '',
    this.colorIndex = 0,
    this.createdAtEpochMs = 0,
    this.updatedAtEpochMs = 0,
  });

  factory ReadingHighlight.fromJson(Map<String, Object?> json) {
    final colorRaw = json['colorIndex'];
    final parsedColor = colorRaw is num ? colorRaw.toInt().clamp(0, 3) : 0;
    return ReadingHighlight(
      id: (json['id'] as String?) ?? '',
      bookId: (json['bookId'] as String?) ?? '',
      chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
      chapterTitle: (json['chapterTitle'] as String?) ?? '',
      startOffset: (json['startOffset'] as num?)?.toInt() ?? 0,
      endOffset: (json['endOffset'] as num?)?.toInt() ?? 0,
      selectedText: (json['selectedText'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      colorIndex: parsedColor,
      createdAtEpochMs: (json['createdAtEpochMs'] as num?)?.toInt() ?? 0,
      updatedAtEpochMs: (json['updatedAtEpochMs'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String bookId;
  final int chapterIndex;
  final String chapterTitle;
  final int startOffset;
  final int endOffset;
  final String selectedText;
  final String note;
  final int colorIndex;
  final int createdAtEpochMs;
  final int updatedAtEpochMs;

  bool get hasNote => note.trim().isNotEmpty;

  ReadingHighlight copyWith({
    String? id,
    String? bookId,
    int? chapterIndex,
    String? chapterTitle,
    int? startOffset,
    int? endOffset,
    String? selectedText,
    String? note,
    int? colorIndex,
    int? createdAtEpochMs,
    int? updatedAtEpochMs,
  }) {
    return ReadingHighlight(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      selectedText: selectedText ?? this.selectedText,
      note: note ?? this.note,
      colorIndex: (colorIndex ?? this.colorIndex).clamp(0, 3),
      createdAtEpochMs: createdAtEpochMs ?? this.createdAtEpochMs,
      updatedAtEpochMs: updatedAtEpochMs ?? this.updatedAtEpochMs,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'bookId': bookId,
        'chapterIndex': chapterIndex,
        'chapterTitle': chapterTitle,
        'startOffset': startOffset,
        'endOffset': endOffset,
        'selectedText': selectedText,
        'note': note,
        'colorIndex': colorIndex,
        'createdAtEpochMs': createdAtEpochMs,
        'updatedAtEpochMs': updatedAtEpochMs,
      };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReadingHighlight &&
            other.id == id &&
            other.bookId == bookId &&
            other.chapterIndex == chapterIndex &&
            other.chapterTitle == chapterTitle &&
            other.startOffset == startOffset &&
            other.endOffset == endOffset &&
            other.selectedText == selectedText &&
            other.note == note &&
            other.colorIndex == colorIndex &&
            other.createdAtEpochMs == createdAtEpochMs &&
            other.updatedAtEpochMs == updatedAtEpochMs;
  }

  @override
  int get hashCode => Object.hash(
        id,
        bookId,
        chapterIndex,
        chapterTitle,
        startOffset,
        endOffset,
        selectedText,
        note,
        colorIndex,
        createdAtEpochMs,
        updatedAtEpochMs,
      );
}
