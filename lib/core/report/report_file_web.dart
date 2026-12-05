import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Downloads the PDF under [fileName]: a link with the download attribute, clicked and removed.
void savePdf(Uint8List pdf, String fileName) {
  final url = web.URL.createObjectURL(
      web.Blob(<web.BlobPart>[pdf.toJS].toJS, web.BlobPropertyBag(type: 'application/pdf')));
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  web.document.body?.append(link);
  link.click();
  link.remove();
  // Let the download start before the address is given back.
  Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}

/// A new browser tab that shows a report's PDF in the browser's own viewer (Gál Timea, 2026-12-05: "Open
/// report" opens it, it is not downloaded; downloading is on the saved assessments page). The tab is opened
/// at once, while the click still counts as the person's, because browsers block tabs opened later; the
/// PDF is put in it when it has come. Where the browser blocks the tab anyway, the PDF is downloaded.
class PdfTab {
  PdfTab._(this._window);

  final web.Window? _window;

  void show(Uint8List pdf, String fileName) {
    final window = _window;
    if (window == null) {
      savePdf(pdf, fileName);
      return;
    }
    // Not given back: the viewer's own download button still needs the address.
    final url = web.URL.createObjectURL(
        web.Blob(<web.BlobPart>[pdf.toJS].toJS, web.BlobPropertyBag(type: 'application/pdf')));
    window.location.href = url;
  }

  void close() => _window?.close();
}

/// Opens the tab with [waiting] in it until the PDF comes.
PdfTab openPdfTab(String waiting) {
  final window = web.window.open('', '_blank');
  if (window != null) {
    window.document.title = waiting;
    window.document.body?.textContent = waiting;
  }
  return PdfTab._(window);
}
