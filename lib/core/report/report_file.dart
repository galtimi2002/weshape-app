import 'dart:typed_data';

import 'report_file_stub.dart' if (dart.library.js_interop) 'report_file_web.dart' as impl;

export 'report_file_stub.dart' if (dart.library.js_interop) 'report_file_web.dart' show PdfTab, openPdfTab;

/// Saves a report's PDF on the person's device under [fileName], the report number
/// ("WSE-2026-12-06-13-10-45-00001-GT-RO-PREMIUM.pdf", Gál Timea 2026-11-22, form from 2026-12-06). In the browser it is downloaded.
void savePdf(Uint8List pdf, String fileName) => impl.savePdf(pdf, fileName);

/// The file name of a report: its number.
String reportFileName(String reportNumber) => '$reportNumber.pdf';
