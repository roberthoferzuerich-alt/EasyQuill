import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/models/note_model.dart';
import '../../../data/services/database_service.dart';
import '../../editor/screens/editor_screen.dart';
import '../../editor/screens/markdown_editor_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final DatabaseService _databaseService = DatabaseService();

  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay = DateTime.now();
  StartingDayOfWeek _startingDayOfWeek = StartingDayOfWeek.monday;

  late Stream<List<NoteModel>> _notesStream;

  @override
  void initState() {
    super.initState();
    _loadStartOfWeek();
    _notesStream = _databaseService.listenToNotes();
  }

  Future<void> _loadStartOfWeek() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final value = prefs.getString('startOfWeek') ?? 'monday';
    setState(() {
      if (value == 'sunday') {
        _startingDayOfWeek = StartingDayOfWeek.sunday;
      } else {
        _startingDayOfWeek = StartingDayOfWeek.monday;
      }
    });
  }

  // Hilfsfunktion: Setzt die Uhrzeit auf 00:00:00, um Tage vergleichen zu können
  DateTime _normalizeDate(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  // Gruppiert alle Notizen nach ihrem Erstelldatum
  Map<DateTime, List<NoteModel>> _groupNotesByDay(List<NoteModel> notes) {
    Map<DateTime, List<NoteModel>> data = {};
    for (var note in notes) {
      final date = _normalizeDate(note.createdAt);
      if (data[date] == null) {
        data[date] = [];
      }
      data[date]!.add(note);
    }
    return data;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Kalender',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: StreamBuilder<List<NoteModel>>(
        stream: _notesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final List<NoteModel> allNotes = (snapshot.data ?? [])
              .where((n) => !n.isDeleted)
              .toList();
          final notesByDay = _groupNotesByDay(allNotes);

          // Hole die Notizen für den aktuell ausgewählten Tag
          final selectedDateNormalized = _selectedDay != null
              ? _normalizeDate(_selectedDay!)
              : null;
          final List<NoteModel> notesForSelectedDay =
              selectedDateNormalized != null
              ? (notesByDay[selectedDateNormalized] ?? [])
              : [];

          return Column(
            children: [
              TableCalendar<NoteModel>(
                firstDay: DateTime.utc(2020, 1, 1),
                lastDay: DateTime.utc(2030, 12, 31),
                focusedDay: _focusedDay,
                selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                startingDayOfWeek: _startingDayOfWeek,
                calendarStyle: const CalendarStyle(
                  todayDecoration: BoxDecoration(
                    color: Colors.amber,
                    shape: BoxShape.circle,
                  ),
                  selectedDecoration: BoxDecoration(
                    color: Colors.black87,
                    shape: BoxShape.circle,
                  ),
                  markerDecoration: BoxDecoration(
                    color: Colors.amber,
                    shape: BoxShape.circle,
                  ),
                ),
                onDaySelected: (selectedDay, focusedDay) {
                  if (!isSameDay(_selectedDay, selectedDay)) {
                    setState(() {
                      _selectedDay = selectedDay;
                      _focusedDay = focusedDay;
                    });
                  }
                },
                // Diese Funktion gibt dem Kalender die Liste der Notizen für einen bestimmten Tag (zeichnet die Punkte)
                eventLoader: (day) {
                  return notesByDay[_normalizeDate(day)] ?? [];
                },
              ),
              const SizedBox(height: 8),
              const Divider(),
              Expanded(
                child: notesForSelectedDay.isEmpty
                    ? const Center(
                        child: Text(
                          'Keine Notizen an diesem Tag.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: notesForSelectedDay.length,
                        itemBuilder: (context, index) {
                          final note = notesForSelectedDay[index];
                          final isDarkCard =
                              Color(note.backgroundColor).computeLuminance() <
                              0.5;
                          final cardTextColor = isDarkCard
                              ? Colors.white
                              : Colors.black87;
                          final cardSubColor = isDarkCard
                              ? Colors.white70
                              : Colors.black54;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            color: Color(note.backgroundColor),
                            child: ListTile(
                              title: Text(
                                note.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: cardTextColor,
                                ),
                              ),
                              subtitle: Text(
                                note.toQuillDocument().toPlainText(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: cardSubColor),
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => note.isMarkdown
                                        ? MarkdownEditorScreen(note: note)
                                        : EditorScreen(note: note),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
