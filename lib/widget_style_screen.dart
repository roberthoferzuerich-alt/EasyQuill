import 'package:flutter/material.dart';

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

          // Die Kachel-Vorschau mit dem dunkelblauen Header
          Card(
            clipBehavior: Clip
                .antiAlias, // Sorgt dafür, dass der Header die abgerundeten Ecken der Card respektiert
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Dunkelblauer Header
                Container(
                  color: Colors.blue.shade900,
                  padding: const EdgeInsets.only(
                    left: 16,
                    right: 8,
                    top: 8,
                    bottom: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Notiz Titel',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      // Der Plus-Button auf der rechten Seite
                      IconButton(
                        icon: const Icon(Icons.add, color: Colors.white),
                        onPressed: () {
                          // Hier wenden wir später das Design an
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Widget-Stil angewendet!'),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                // Inhalt der Vorschau-Kachel
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(16),
                  child: const Text(
                    'Dies ist eine Vorschau, wie deine Notiz mit diesem Widget-Stil aussehen wird. Klicke auf das Plus im Header, um diesen Stil für deine Notizen anzuwenden.',
                    style: TextStyle(color: Colors.black87, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
