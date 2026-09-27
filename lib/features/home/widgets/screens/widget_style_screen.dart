import 'package:flutter/material.dart';
import 'note_selection_screen.dart';

class WidgetStyleScreen extends StatelessWidget {
  const WidgetStyleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Wähle einen Widget-Stil',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Text(
            'Widget für einzelne Notiz',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 16),

          // Horizontale Liste für die Widget-Vorschauen
          SizedBox(
            height: 220, // Feste Höhe für die Vorschau-Kacheln
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildWidgetPreview(
                  context: context,
                  styleId: 1,
                  headerColor: Colors.blue.shade900,
                  title: 'Dunkler Header',
                ),
                const SizedBox(width: 16),
                _buildWidgetPreview(
                  context: context,
                  styleId: 2,
                  headerColor: Colors.green.shade800,
                  title: 'Grüner Header',
                ),
              ],
            ),
          ),
          // Hier könnten später weitere Widget-Typen folgen (z.B. für Listen)
        ],
      ),
    );
  }

  // Hilfs-Widget, um eine einzelne Vorschau-Kachel zu bauen
  Widget _buildWidgetPreview({
    required BuildContext context,
    required int styleId,
    required Color headerColor,
    required String title,
  }) {
    return SizedBox(
      width: 250, // Feste Breite für die Kacheln in der horizontalen Liste
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Der farbige Header
            Container(
              color: headerColor,
              padding: const EdgeInsets.only(
                left: 16,
                right: 8,
                top: 8,
                bottom: 8,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  // Der Plus-Button, der zum neuen Screen navigiert
                  IconButton(
                    icon: const Icon(Icons.add, color: Colors.white),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              NoteSelectionScreen(styleId: styleId),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            // Der Inhaltsbereich der Vorschau
            Expanded(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(16),
                child: const Text(
                  'Klicke auf das Plus, um diesen Stil für eine Notiz auszuwählen.',
                  style: TextStyle(color: Colors.black87, height: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
