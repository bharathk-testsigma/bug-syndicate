// Stable test ids. Each id is both a Flutter Key (for widget and integration tests) and a semantics
// identifier, which Android reports as the element's resource-id and iOS as its accessibilityIdentifier,
// so Appium-based tools (Testsigma, Arcus and others) can find it with an id locator.
//
// Measured on an Android 14 emulator (uiautomator dump of a release-style build):
//   - text fields, switches and plain text: Semantics(identifier) lands on the EditText/Switch/View itself;
//   - buttons and tappable rows: only MergeSemantics + Semantics(identifier) puts the id on the Button node;
//     without the merge the id lands on a non-clickable wrapper View.
import 'package:flutter/widgets.dart';

class Tid extends StatelessWidget {
  /// Text fields, switches, text and other single semantics nodes.
  const Tid(this.id, {super.key, required this.child, this.semanticsId}) : _mode = _Mode.plain;

  /// Buttons, tappable rows, checkboxes: anything the user taps.
  const Tid.tap(this.id, {super.key, required this.child, this.semanticsId}) : _mode = _Mode.tap;

  /// Regions that hold other elements: panels, lists, dialogs, sheets.
  const Tid.box(this.id, {super.key, required this.child, this.semanticsId}) : _mode = _Mode.box;

  final String id;
  final Widget child;

  /// What automation sees, when it must differ from the widget-test key.
  final String? semanticsId;
  final _Mode _mode;

  @override
  Widget build(BuildContext context) {
    final sid = semanticsId ?? id;
    final keyed = KeyedSubtree(key: ValueKey<String>(id), child: child);
    switch (_mode) {
      case _Mode.tap:
        return MergeSemantics(child: Semantics(identifier: sid, child: keyed));
      case _Mode.box:
        return Semantics(identifier: sid, container: true, explicitChildNodes: true, child: keyed);
      case _Mode.plain:
        return Semantics(identifier: sid, child: keyed);
    }
  }
}

enum _Mode { plain, tap, box }

/// Wraps [child] in a [Tid] only when [id] is given.
Widget tid(String? id, Widget child) => id == null ? child : Tid(id, child: child);
Widget tidTap(String? id, Widget child) => id == null ? child : Tid.tap(id, child: child);
Widget tidBox(String? id, Widget child) => id == null ? child : Tid.box(id, child: child);
