import 'package:flutter/widgets.dart';

/// Whether the on-screen keyboard is open, asked from the view itself: a [Scaffold] makes room for
/// the keyboard and takes it out of [MediaQuery], so inside its body that always reads as closed
/// (KAN-356). It does not rebuild its caller; a page that must follow it is laid out again as the
/// height left for it changes.
bool keyboardOpen(BuildContext context) => View.of(context).viewInsets.bottom > 0;
