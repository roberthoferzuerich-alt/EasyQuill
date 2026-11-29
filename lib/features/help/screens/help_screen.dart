import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  // Lädt den Inhalt der Markdown-Datei aus den Assets
  Future<String> _loadHelpText() async {
    return await rootBundle.loadString('assets/md/help.md');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hilfe-Center'), elevation: 0),
      body: FutureBuilder<String>(
        future: _loadHelpText(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Fehler beim Laden der Hilfe: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('Hilfe-Datei ist leer.'));
          }

          return Markdown(
            data: snapshot.data!,
            styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                .copyWith(
                  p: const TextStyle(fontSize: 16, height: 1.5),
                  h1: const TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                  ),
                  h2: const TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                  ),
                  h3: const TextStyle(color: Colors.amber),
                ),
          );
        },
      ),
    );
  }
}
