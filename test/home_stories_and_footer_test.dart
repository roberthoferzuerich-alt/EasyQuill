import 'dart:async';
import 'dart:typed_data';
import 'package:easy_quill/data/models/note_model.dart';
import 'package:easy_quill/data/services/database_backend.dart';
import 'package:easy_quill/data/services/database_service.dart';
import 'package:easy_quill/features/home/screens/home_screen.dart';
import 'package:easy_quill/features/home/services/filesystem_tree_service.dart';
import 'package:easy_quill/features/home/widgets/manuals_filesystem_tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestHomeBackend implements DatabaseBackend {
  final List<NoteModel> _notes;
  final String storagePath;
  final StreamController<List<NoteModel>> _controller =
      StreamController<List<NoteModel>>.broadcast();

  _TestHomeBackend({
    required List<NoteModel> initialNotes,
    required this.storagePath,
  }) : _notes = List<NoteModel>.from(initialNotes);

  @override
  Stream<List<NoteModel>> get notesStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<List<NoteModel>> getAllNotes() async => List<NoteModel>.from(_notes);

  @override
  Future<void> saveNote(NoteModel note) async {
    _notes.add(note);
    _controller.add(List<NoteModel>.from(_notes));
  }

  @override
  Future<void> deleteNote(int id) async {
    _notes.removeWhere((n) => n.id == id);
    _controller.add(List<NoteModel>.from(_notes));
  }

  @override
  Future<void> replaceAllNotes(List<NoteModel> notes) async {
    _notes
      ..clear()
      ..addAll(notes);
    _controller.add(List<NoteModel>.from(_notes));
  }

  @override
  Future<String> getStoragePath() async => storagePath;

  @override
  Future<void> createBackup(String targetPath) async {}

  @override
  Future<Uint8List> getBackupBytes() async => Uint8List(0);

  @override
  Future<String> getBackupsDirectoryPath() async => '/tmp/backups';

  @override
  Future<String> createLocalBackup({String prefix = 'backup'}) async =>
      '/tmp/backups/$prefix.isar';

  @override
  Future<List<String>> getLocalBackupPaths() async => [];

  @override
  Future<void> deleteBackup(String path) async {}

  @override
  Future<bool> restoreBackup(String backupPath) async => true;
}

void main() {
  testWidgets(
    'HomeScreen shows Geschichten tab with Zoe & Jil links and storage footer',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'user_categories': ['Privatleben', 'Einkaufen'],
        'manuals_tree_root_path': '',
        'bundled_plans_seeded_v1': true,
      });

      final now = DateTime(2026, 12, 22, 20, 0);
      final backend = _TestHomeBackend(
        storagePath: r'C:\Users\Demo\Documents\default.isar',
        initialNotes: [
          NoteModel(
            title: 'Zoe begegnet Luminos',
            contentJson: '',
            createdAt: now,
            updatedAt: now,
            isMarkdown: true,
            markdownText: 'Eine magische Gute-Nacht-Geschichte für Zoe.',
            tags: ['Geschichten', 'Zoe'],
          )..id = 1,
          NoteModel(
            title: 'Jil und der kleine Drache',
            contentJson: '',
            createdAt: now,
            updatedAt: now,
            isMarkdown: true,
            markdownText: 'Ein Abenteuer für Jil.',
            tags: ['Geschichten', 'Jil'],
          )..id = 2,
          NoteModel(
            title: 'Einkaufsliste',
            contentJson: '',
            createdAt: now,
            updatedAt: now,
            isMarkdown: true,
            markdownText: '- Milch\n- Brot',
            tags: ['Einkaufen'],
          )..id = 3,
          NoteModel(
            title: 'Funkel, Mina und der Regenbogen-Stein',
            contentJson: '',
            createdAt: now,
            updatedAt: now,
            isMarkdown: true,
            markdownText: '*Eine Geschichte für Zoe*',
            tags: [],
          )..id = 4,
          NoteModel(
            title: 'Installationsanleitung: TP-Link Powerline',
            contentJson: '',
            createdAt: now,
            updatedAt: now,
            isMarkdown: true,
            markdownText: 'Schritt-für-Schritt Einrichtung.',
            tags: [],
          )..id = 5,
        ],
      );

      DatabaseService.setBackendForTesting(backend);

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      // 1. Storage Footer zeigt den Speicherpfad an
      expect(find.byKey(const Key('storage_path_footer')), findsOneWidget);
      expect(
        find.text(r'Speicherort: C:\Users\Demo\Documents\default.isar'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('copy_storage_path_button')), findsOneWidget);

      // 2. Reiter "Geschichten" ist vorhanden; Unterleiste erst nach Auswahl sichtbar
      expect(find.text('Geschichten'), findsOneWidget);
      expect(find.byKey(const Key('stories_sub_bar')), findsNothing);

      await tester.tap(find.text('Geschichten'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stories_sub_bar')), findsOneWidget);
      expect(find.byKey(const Key('story_link_Zoe')), findsOneWidget);
      expect(find.byKey(const Key('story_link_Jil')), findsOneWidget);

      // Beide Geschichten sichtbar, Einkaufsliste ausgeblendet
      expect(find.text('Zoe begegnet Luminos'), findsOneWidget);
      expect(find.text('Jil und der kleine Drache'), findsOneWidget);
      expect(find.text('Einkaufsliste'), findsNothing);

      // 3. Filter auf Zoe (inkl. Geschichte mit "Zoe" nur im Markdown-Text)
      await tester.tap(find.byKey(const Key('story_link_Zoe')));
      await tester.pumpAndSettle();

      expect(find.text('Zoe begegnet Luminos'), findsOneWidget);
      expect(find.text('Funkel, Mina und der Regenbogen-Stein'), findsOneWidget);
      expect(find.text('Jil und der kleine Drache'), findsNothing);

      // 4. Filter auf Jil
      await tester.tap(find.byKey(const Key('story_link_Jil')));
      await tester.pumpAndSettle();

      expect(find.text('Zoe begegnet Luminos'), findsNothing);
      expect(find.text('Jil und der kleine Drache'), findsOneWidget);

      // 5. Zurück auf "Alle Geschichten"
      await tester.tap(find.byKey(const Key('story_link_all')));
      await tester.pumpAndSettle();

      expect(find.text('Zoe begegnet Luminos'), findsOneWidget);
      expect(find.text('Jil und der kleine Drache'), findsOneWidget);

      // 6. Reiter "Benutzeranleitungen" zeigt Anleitungen & Dateisystem-Baum links
      expect(find.byKey(const Key('manuals_filesystem_tree')), findsNothing);
      expect(find.text('Benutzeranleitungen'), findsOneWidget);
      await tester.tap(find.text('Benutzeranleitungen'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('manuals_filesystem_tree')), findsOneWidget);
      // Vorgeschlagene Themen-Unterordner sind sichtbar
      expect(
        find.byKey(const Key('fs_subfolder_Netzwerk & Hardware')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('fs_subfolder_PC & Betriebssysteme')),
        findsOneWidget,
      );
      expect(
        find.text('Installationsanleitung: TP-Link Powerline'),
        findsWidgets,
      );
      expect(find.text('Zoe begegnet Luminos'), findsNothing);
      expect(find.text('Einkaufsliste'), findsNothing);

      // Klick auf Unterordner "Netzwerk & Hardware" filtert auf TP-Link
      await tester.tap(
        find.byKey(const Key('fs_subfolder_Netzwerk & Hardware')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Installationsanleitung: TP-Link Powerline'),
        findsWidgets,
      );

      // 7. Trennlinie zwischen Navigation und Hauptfenster lässt sich verstellen
      final sidebarBefore = tester.getSize(
        find.byKey(const Key('manuals_sidebar_container')),
      );
      expect(sidebarBefore.width, 260.0);

      await tester.drag(
        find.byKey(const Key('manuals_sidebar_divider')),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();

      final sidebarAfter = tester.getSize(
        find.byKey(const Key('manuals_sidebar_container')),
      );
      expect(sidebarAfter.width, greaterThan(sidebarBefore.width));
    },
  );

  testWidgets(
    'ManualsFilesystemTree expands nested folders and lists files',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: ManualsFilesystemTree(
                manualNotes: const [],
                initialRootPath: '/docs',
                listDirectoryOverride: (path, {onlyMarkdownAndText = false}) async {
                  if (path == '/docs') {
                    return const [
                      FsTreeNode(
                        name: 'Netzwerk',
                        path: '/docs/Netzwerk',
                        isDirectory: true,
                      ),
                      FsTreeNode(
                        name: 'Handbuch.md',
                        path: '/docs/Handbuch.md',
                        isDirectory: false,
                      ),
                    ];
                  }
                  if (path == '/docs/Netzwerk') {
                    return const [
                      FsTreeNode(
                        name: 'TP-Link.md',
                        path: '/docs/Netzwerk/TP-Link.md',
                        isDirectory: false,
                      ),
                    ];
                  }
                  return const [];
                },
                onOpenNote: (_) {},
                onOpenLocalFile: (_, __) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Netzwerk'), findsOneWidget);
      expect(find.text('Handbuch.md'), findsOneWidget);
      expect(find.text('TP-Link.md'), findsNothing);

      // Ordner "Netzwerk" aufklappen
      await tester.tap(find.byKey(const Key('fs_node_/docs/Netzwerk')));
      await tester.pumpAndSettle();

      expect(find.text('TP-Link.md'), findsOneWidget);

      // Releases-Knoten im Baum aufklappen und Detail-Dialog öffnen
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      final relLabel = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('fs_releases_root')),
              matching: find.byType(Text),
            ),
          )
          .data;
      expect(relLabel, startsWith('Releases ('));
      expect(relLabel, isNot('Releases (0)'));

      await tester.tap(find.byKey(const Key('fs_releases_root')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fs_release_1.9.1')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('fs_release_1.9.1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fs_release_1.9.1')));
      await tester.pumpAndSettle();

      expect(find.text('Version 1.9.1'), findsOneWidget);
      expect(find.text('Alle Releases öffnen'), findsOneWidget);
    },
  );
}
