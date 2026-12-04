# PDFSucher 1.5.2 (Build 27)

Schnellere Indizierung und erkannter Text, der einen gelöschten Index überdauert.

- **PowerPoint sofort durchsuchbar:** Wie Word seit 1.4.0 wird der Text jeder sichtbaren Folie schon beim ersten
  Einlesen gespeichert, je Folie auf der richtigen Seite. Das kostet wenige Millisekunden je Datei; das Setzen der Folien
  ersetzt den vorläufigen Text danach wie bisher.
- **Große PDFs parallel eingelesen:** Ab 500 Seiten wird eine PDF in bis zu 4 Teilen gleichzeitig gelesen. Gemessen
  1,7- bis 4-mal schneller je Datei, mit identischem Text. Eine einzelne große Datei hält das Ende der ersten Phase nicht
  mehr allein auf.
- **Erkannter Text bleibt beim Index-Löschen erhalten:** Die Texterkennung wird zusätzlich in einer eigenen Datei
  (`OCR-Cache.sqlite` neben den Indexen) gespeichert. Ein neu aufgebauter Index übernimmt sie, statt Bilder und Scans
  noch einmal zu erkennen (gemessen: 200 Bilder 15,9 s → 0,07 s). Gilt für Text, der ab 1.5.2 erkannt wird.
  „Texterkennung neu ausführen“ erkennt weiterhin wirklich neu.
- **Einstellungen → Speicher:** neue Zeile „Gespeicherte Texterkennung“ mit Größe und „Leeren …“. Leeren lässt den
  durchsuchbaren Text in den Indexen unberührt.

Der Index bleibt erhalten, es gibt keinen Neuaufbau.
