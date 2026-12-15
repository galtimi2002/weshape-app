import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/weshape_palette.dart';

/// A short red line at the bottom middle of the screen when something went wrong (Gál Timea,
/// 2026-12-05): no box, no background, readable on light and dark alike. It stays about ten
/// seconds, and goes as soon as another tab is opened.
class ErrorLine {
  ErrorLine._();

  static final text = ValueNotifier<String?>(null);
  static Timer? _timer;

  static void show(String message) {
    // Where it was shown from, in the browser console: the line says nothing of the cause (Gál Timea, 2026-12-15).
    debugPrint('ErrorLine: $message\n${StackTrace.current}');
    text.value = message;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 10), clear);
  }

  static void clear() {
    _timer?.cancel();
    _timer = null;
    text.value = null;
  }
}

/// Where [ErrorLine] shows: put at the bottom of a page's stack.
class ErrorLineView extends StatelessWidget {
  const ErrorLineView({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IgnorePointer(
      child: ValueListenableBuilder<String?>(
        valueListenable: ErrorLine.text,
        builder: (context, message, _) => AnimatedOpacity(
          opacity: message == null ? 0 : 1,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
            child: Text(
              message ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.error),
            ),
          ),
        ),
      ),
    );
  }
}
