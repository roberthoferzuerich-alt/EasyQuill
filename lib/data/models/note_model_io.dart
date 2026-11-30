import 'package:isar_community/isar.dart';

part 'note_model_io.g.dart';

@collection
class NoteModel {
  static const int autoIncrementId = Isar.autoIncrement;

  Id id = Isar.autoIncrement;

  String title;

  // Delta-Format von Quill als JSON-String
  String contentJson;

  // Farbe als Hex-Int (z.B. 0xFFFFA726 für Orange)
  int backgroundColor;

  DateTime createdAt;
  DateTime updatedAt;

  List<String> tags;
  bool isPinned;
  bool isDeleted;
  bool isArchived;
  bool isLocked;
  String fontFamily;
  double fontSizeMultiplier;
  bool isMarkdown;
  String markdownText;
  DateTime? reminderAt;
  String? backgroundPattern;
  double? backgroundOpacity;

  NoteModel({
    required this.title,
    required this.contentJson,
    this.backgroundColor = 0xFFFFFFFF,
    required this.createdAt,
    required this.updatedAt,
    this.tags = const [],
    this.isPinned = false,
    this.isDeleted = false,
    this.isArchived = false,
    this.isLocked = false,
    this.fontFamily = 'Standard',
    this.fontSizeMultiplier = 1.0,
    this.isMarkdown = false,
    this.markdownText = '',
    this.reminderAt,
    this.backgroundPattern,
    this.backgroundOpacity,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'contentJson': contentJson,
      'backgroundColor': backgroundColor,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'tags': tags,
      'isPinned': isPinned,
      'isDeleted': isDeleted,
      'isArchived': isArchived,
      'isLocked': isLocked,
      'fontFamily': fontFamily,
      'fontSizeMultiplier': fontSizeMultiplier,
      'isMarkdown': isMarkdown,
      'markdownText': markdownText,
      'reminderAt': reminderAt?.toIso8601String(),
      'backgroundPattern': backgroundPattern,
      'backgroundOpacity': backgroundOpacity,
    };
  }

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    final note = NoteModel(
      title: json['title'] ?? '',
      contentJson: json['contentJson'] ?? '',
      backgroundColor: json['backgroundColor'] ?? 0xFFFFFFFF,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'])
          : DateTime.now(),
      tags:
          (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
              [],
      isPinned: json['isPinned'] ?? false,
      isDeleted: json['isDeleted'] ?? false,
      isArchived: json['isArchived'] ?? false,
      isLocked: json['isLocked'] ?? false,
      fontFamily: json['fontFamily'] ?? 'Standard',
      fontSizeMultiplier:
          (json['fontSizeMultiplier'] as num?)?.toDouble() ?? 1.0,
      isMarkdown: json['isMarkdown'] ?? false,
      markdownText: json['markdownText'] ?? '',
      reminderAt: json['reminderAt'] != null
          ? DateTime.parse(json['reminderAt'])
          : null,
      backgroundPattern: json['backgroundPattern'],
      backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble(),
    );
    if (json['id'] != null) {
      note.id = json['id'] as int;
    }
    return note;
  }
}
