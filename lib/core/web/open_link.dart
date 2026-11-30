import 'open_link_stub.dart' if (dart.library.js_interop) 'open_link_web.dart' as impl;

/// Opens a web address in a new tab, without giving the page a way back to the app. Only http and https.
void openLink(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
  impl.openLink(uri.toString());
}
