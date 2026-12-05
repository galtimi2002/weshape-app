import 'dart:typed_data';

/// Outside the browser (tests, desktop runs) there is nowhere to save a PDF yet.
void savePdf(Uint8List pdf, String fileName) {}

/// Outside the browser there is no tab to open.
class PdfTab {
  void show(Uint8List pdf, String fileName) {}
  void close() {}
}

PdfTab openPdfTab(String waiting) => PdfTab();
