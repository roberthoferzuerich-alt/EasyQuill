import 'dart:convert';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:easy_quill/data/models/note_model.dart';

void main() {
  group('NoteModel serialization', () {
    test('toJson and fromJson preserve all fields', () {
      final created = DateTime(2026, 5, 10, 9, 30);
      final updated = DateTime(2026, 5, 11, 14, 15);
      final reminder = DateTime(2026, 5, 12, 8, 0);

      final original = NoteModel(
        title: 'Einkaufsliste',
        contentJson: jsonEncode([
          {'insert': 'Milch und Brot\n'},
        ]),
        backgroundColor: 0xFFFFF8E1,
        createdAt: created,
        updatedAt: updated,
        tags: ['Privat', 'Wichtig'],
        isPinned: true,
        isDeleted: false,
        isArchived: true,
        isLocked: true,
        fontFamily: 'Roboto',
        fontSizeMultiplier: 1.25,
        isMarkdown: false,
        markdownText: '# Einkauf',
        reminderAt: reminder,
        backgroundPattern: 'grid',
        backgroundOpacity: 0.35,
      )..id = 42;

      final restored = NoteModel.fromJson(original.toJson());

      expect(restored.id, 42);
      expect(restored.title, 'Einkaufsliste');
      expect(restored.contentJson, original.contentJson);
      expect(restored.backgroundColor, 0xFFFFF8E1);
      expect(restored.createdAt, created);
      expect(restored.updatedAt, updated);
      expect(restored.tags, ['Privat', 'Wichtig']);
      expect(restored.isPinned, isTrue);
      expect(restored.isDeleted, isFalse);
      expect(restored.isArchived, isTrue);
      expect(restored.isLocked, isTrue);
      expect(restored.fontFamily, 'Roboto');
      expect(restored.fontSizeMultiplier, 1.25);
      expect(restored.isMarkdown, isFalse);
      expect(restored.markdownText, '# Einkauf');
      expect(restored.reminderAt, reminder);
      expect(restored.backgroundPattern, 'grid');
      expect(restored.backgroundOpacity, 0.35);
    });

    test('fromJson applies defaults for missing fields', () {
      final restored = NoteModel.fromJson(<String, dynamic>{});

      expect(restored.title, '');
      expect(restored.contentJson, '');
      expect(restored.backgroundColor, 0xFFFFFFFF);
      expect(restored.tags, isEmpty);
      expect(restored.isPinned, isFalse);
      expect(restored.isDeleted, isFalse);
      expect(restored.isArchived, isFalse);
      expect(restored.fontFamily, 'Standard');
      expect(restored.fontSizeMultiplier, 1.0);
      expect(restored.isMarkdown, isFalse);
      expect(restored.markdownText, '');
      expect(restored.reminderAt, isNull);
    });
  });

  group('NoteModelMapping', () {
    test('toQuillDocument parses valid Quill Delta JSON', () {
      final note = NoteModel(
        title: 'Test',
        contentJson: jsonEncode([
          {'insert': 'Hallo Welt\n'},
        ]),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final doc = note.toQuillDocument();
      expect(doc.toPlainText().trim(), 'Hallo Welt');
    });

    test('toQuillDocument returns markdownText when isMarkdown is true', () {
      final note = NoteModel(
        title: 'MD',
        contentJson: '',
        isMarkdown: true,
        markdownText: '# Überschrift\nText',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final doc = note.toQuillDocument();
      expect(doc.toPlainText().trim(), '# Überschrift\nText');
    });

    test('toQuillDocument falls back to empty document on invalid JSON', () {
      final note = NoteModel(
        title: 'Kaputt',
        contentJson: '{not valid json',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final doc = note.toQuillDocument();
      expect(doc.toPlainText().trim(), isEmpty);
    });

    test('updateContentFromQuill serializes document and updates timestamp', () {
      final initialTime = DateTime(2020, 1, 1);
      final note = NoteModel(
        title: 'Update',
        contentJson: '',
        createdAt: initialTime,
        updatedAt: initialTime,
      );

      final doc = quill.Document()..insert(0, 'Neuer Inhalt');
      note.updateContentFromQuill(doc);

      expect(note.toQuillDocument().toPlainText().trim(), 'Neuer Inhalt');
      expect(note.updatedAt.isAfter(initialTime), isTrue);
    });
  });
}
