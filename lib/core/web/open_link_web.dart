import 'package:web/web.dart' as web;

/// A new tab, with no opener and no referrer.
void openLink(String url) => web.window.open(url, '_blank', 'noopener,noreferrer');
