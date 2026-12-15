import 'tab_memory_stub.dart' if (dart.library.js_interop) 'tab_memory_web.dart' as impl;

/// The tab on show, kept for a reload of the page (Gál Timea, 2026-12-15): refreshing goes back to the map, the
/// assessment, the saved assessments or the installers, wherever the person was. In the browser it lives in the
/// tab's session storage, so a reload keeps it while a new tab or a new visit still opens on the map.
class TabMemory {
  TabMemory._();

  static String? read() => impl.read();

  static void write(String tab) => impl.write(tab);
}
