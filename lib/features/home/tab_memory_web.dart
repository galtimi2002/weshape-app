import 'package:web/web.dart' as web;

const _key = 'weshape.tab';

String? read() {
  try {
    return web.window.sessionStorage.getItem(_key);
  } catch (_) {
    // Storage can be off (some private windows).
    return null;
  }
}

void write(String tab) {
  try {
    web.window.sessionStorage.setItem(_key, tab);
  } catch (_) {
    // Storage can be off: the tab is simply not kept.
  }
}
