// Form controls. Each control's own element carries the test id (the EditText, the switch, the option),
// and its messages carry "<id>-error", "<id>-success" and "<id>-hint", matching the web app's ids.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import 'theme.dart';
import 'tid.dart';
import 'widgets.dart';

class FieldMessage extends StatelessWidget {
  const FieldMessage({super.key, this.error, this.success, this.hint, this.testId});
  final String? error, success, hint, testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (error != null && error!.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: tid(
          testId == null ? null : '$testId-error',
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.error_outline_rounded, size: 16, color: p.error)),
              const SizedBox(width: 6),
              Expanded(child: Text(error!, style: ts(13.5, FontWeight.w600, p.error, height: 1.35))),
            ]),
          ),
        ),
      );
    }
    if (success != null && success!.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: tid(
          testId == null ? null : '$testId-success',
          Row(children: [
            Icon(Icons.check_circle_outline_rounded, size: 16, color: p.success),
            const SizedBox(width: 6),
            Expanded(child: Text(success!, style: ts(13.5, FontWeight.w600, p.success, height: 1.35))),
          ]),
        ),
      );
    }
    if (hint != null && hint!.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: tid(testId == null ? null : '$testId-hint', Text(hint!, style: ts(13, FontWeight.w500, p.text2, height: 1.35))),
      );
    }
    return const SizedBox.shrink();
  }
}

InputDecoration fieldDecoration(BuildContext context, {required String label, String? placeholder, bool error = false, Widget? suffix, Widget? prefix, bool success = false}) {
  final p = context.pal;
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    hintText: placeholder,
    suffixIcon: suffix,
    prefixIcon: prefix,
    counterText: '',
    enabledBorder: error ? b(p.error, 1.5) : (success ? b(p.success, 1.5) : b(p.edge)),
    focusedBorder: error ? b(p.error, 2) : b(p.link, 2),
  );
}

class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    this.controller,
    this.onChanged,
    this.error,
    this.success,
    this.hint,
    this.placeholder,
    this.testId,
    this.semanticsId,
    this.keyboard,
    this.obscure = false,
    this.suffix,
    this.prefix,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.formatters,
    this.caps = TextCapitalization.none,
    this.autofocus = false,
    this.focusNode,
    this.onSubmitted,
    this.enabled = true,
    this.autofill,
    this.action,
    this.readOnly = false,
    this.onTap,
    this.enableInteractiveSelection,
    this.contextMenuBuilder,
  });

  final String label;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final String? error, success, hint, placeholder, testId;

  /// Overrides the automation id (the widget-test key stays [testId]).
  final String? semanticsId;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffix, prefix;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization caps;
  final bool autofocus;
  final FocusNode? focusNode;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final Iterable<String>? autofill;
  final TextInputAction? action;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool? enableInteractiveSelection;
  final EditableTextContextMenuBuilder? contextMenuBuilder;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final field = TextField(
      controller: controller,
      onChanged: onChanged,
      decoration: fieldDecoration(context, label: label, placeholder: placeholder, error: error != null && error!.isNotEmpty, suffix: suffix, prefix: prefix, success: success != null),
      keyboardType: keyboard,
      obscureText: obscure,
      maxLength: maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      maxLines: obscure ? 1 : maxLines,
      minLines: minLines,
      inputFormatters: formatters,
      textCapitalization: caps,
      autofocus: autofocus,
      focusNode: focusNode,
      onSubmitted: onSubmitted,
      enabled: enabled,
      autofillHints: autofill,
      textInputAction: action,
      readOnly: readOnly,
      onTap: onTap,
      enableInteractiveSelection: enableInteractiveSelection,
      contextMenuBuilder: contextMenuBuilder ?? _defaultMenu,
      style: ts(16, FontWeight.w600, p.text, features: tabular),
      autocorrect: false,
      enableSuggestions: !obscure,
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      testId == null ? field : Tid(testId!, semanticsId: semanticsId, child: field),
      FieldMessage(error: error, success: success, hint: hint, testId: testId),
    ]);
  }

  static Widget _defaultMenu(BuildContext context, EditableTextState state) => AdaptiveTextSelectionToolbar.editableText(editableTextState: state);
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.label, required this.controller, this.onChanged, this.error, this.testId, this.showStrength = false, this.onSubmitted, this.autofill, this.action});
  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? error;
  final String? testId;
  final bool showStrength;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofill;
  final TextInputAction? action;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final level = passwordStrength(widget.controller.text);
    final toggle = IconBtn(
      _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      tooltip: _show ? 'Hide password' : 'Show password',
      onPressed: () => setState(() => _show = !_show),
      testId: widget.testId == null ? null : '${widget.testId}-toggle',
      size: 20,
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Field(
        label: widget.label,
        controller: widget.controller,
        onChanged: (v) {
          widget.onChanged?.call(v);
          if (widget.showStrength) setState(() {});
        },
        error: widget.error,
        testId: widget.testId,
        obscure: !_show,
        suffix: toggle,
        onSubmitted: widget.onSubmitted,
        autofill: widget.autofill,
        action: widget.action,
        keyboard: TextInputType.visiblePassword,
      ),
      if (widget.showStrength)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ExcludeSemantics(
              child: Row(children: [
                for (var i = 1; i <= 4; i++)
                  Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: i <= level ? [p.border, p.coral, p.sun, p.mint, p.success][level] : p.border,
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            tid(
              widget.testId == null ? null : '${widget.testId}-strength',
              Semantics(
                liveRegion: true,
                child: Text(
                  level > 0 ? 'Password strength: ${['', 'Weak', 'Fair', 'Good', 'Strong'][level]}' : 'Use 8 or more characters with an uppercase letter, a lowercase letter, a number and a symbol.',
                  style: ts(13, FontWeight.w500, p.text2, height: 1.35),
                ),
              ),
            ),
          ]),
        ),
    ]);
  }
}

class Opt<T> {
  const Opt(this.value, this.label, {this.detail, this.disabled = false});
  final T value;
  final String label;
  final String? detail;
  final bool disabled;
}

/// A select box. Tapping it opens a sheet with every option ("<id>-option-<value>").
class SelectField<T> extends StatelessWidget {
  const SelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Choose…',
    this.error,
    this.hint,
    this.testId,
    this.semanticsId,
    this.enabled = true,
  });

  final String label;
  final T? value;
  final List<Opt<T>> options;
  final ValueChanged<T> onChanged;
  final String placeholder;
  final String? error, hint, testId, semanticsId;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Opt<T>? current;
    for (final o in options) {
      if (o.value == value) current = o;
    }
    final shown = current?.label ?? placeholder;
    final box = Semantics(
      button: true,
      enabled: enabled,
      label: '$label, $shown',
      excludeSemantics: true,
      onTap: enabled ? () => _open(context) : null,
      child: InkWell(
        onTap: enabled ? () => _open(context) : null,
        borderRadius: BorderRadius.circular(6),
        child: InputDecorator(
          decoration: fieldDecoration(context, label: label, error: error != null, suffix: Icon(Icons.expand_more_rounded, color: p.ink)),
          isEmpty: false,
          child: Text(shown, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(16, FontWeight.w600, current == null ? p.disabled : p.text, features: tabular)),
        ),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      testId == null ? box : Tid.tap(testId!, semanticsId: semanticsId, child: box),
      FieldMessage(error: error, hint: hint, testId: testId),
    ]);
  }

  Future<void> _open(BuildContext context) async {
    final id = testId;
    final picked = await showModalBottomSheet<Opt<T>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final p = ctx.pal;
        return Tid.box(
          id == null ? 'select-sheet' : '$id-sheet',
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Semantics(header: true, child: Text(label, style: ts(19, FontWeight.w800, p.text)))),
              Flexible(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
                  for (final o in options)
                    Tid.tap(
                      id == null ? 'option-${o.value}' : '$id-option-${o.value}',
                      child: ListTile(
                        enabled: !o.disabled,
                        selected: o.value == value,
                        selectedTileColor: p.sun.withValues(alpha: 0.35),
                        selectedColor: p.text,
                        title: Text(o.label, style: ts(15.5, FontWeight.w600, o.disabled ? p.disabled : p.text, features: tabular)),
                        subtitle: o.detail == null ? null : Text(o.detail!, style: ts(13.5, FontWeight.w500, p.text2)),
                        trailing: o.value == value ? Icon(Icons.check_rounded, color: p.ink) : null,
                        onTap: o.disabled ? null : () => Navigator.of(ctx).pop(o),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
    if (picked != null) onChanged(picked.value);
  }
}

/// Radio options as bordered tiles ("<id>-<value>").
class RadioChoices<T> extends StatelessWidget {
  const RadioChoices({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.testId, this.inline = true, this.error});
  final String label;
  final T? value;
  final List<Opt<T>> options;
  final ValueChanged<T> onChanged;
  final String? testId;
  final bool inline;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget tile(Opt<T> o) {
      final on = o.value == value;
      return Tid.tap(
        testId == null ? 'radio-${o.value}' : '$testId-${o.value}',
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          enabled: !o.disabled,
          child: InkWell(
            onTap: o.disabled ? null : () => onChanged(o.value),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
              decoration: BoxDecoration(
                color: on ? p.sun.withValues(alpha: p.dark ? 0.18 : 0.30) : p.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: on ? p.ink : p.edge, width: on ? 1.5 : 1),
              ),
              child: Row(mainAxisSize: inline ? MainAxisSize.min : MainAxisSize.max, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 20, color: o.disabled ? p.disabled : p.ink),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(o.label, style: ts(15, FontWeight.w700, o.disabled ? p.disabled : p.text)),
                    if (o.detail != null) Text(o.detail!, style: ts(13, FontWeight.w500, p.text2, height: 1.3)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return tidBox(
      testId,
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: ts(14, FontWeight.w700, p.text)),
        const SizedBox(height: 8),
        if (inline) Wrap(spacing: 8, runSpacing: 8, children: [for (final o in options) tile(o)]) else ...gapped([for (final o in options) tile(o)], 8),
        FieldMessage(error: error, testId: testId),
      ]),
    );
  }
}

class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.label, required this.value, required this.onChanged, this.error, this.testId});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? error, testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      tidTap(
        testId,
        InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
              Expanded(child: Padding(padding: const EdgeInsets.only(top: 12), child: Text(label, style: ts(14.5, FontWeight.w600, p.text, height: 1.4)))),
            ]),
          ),
        ),
      ),
      FieldMessage(error: error, testId: testId),
    ]);
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.label, this.description, required this.value, required this.onChanged, this.testId, this.enabled = true, this.divider = true});
  final String label;
  final String? description;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? testId;
  final bool enabled;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: divider ? Border(top: BorderSide(color: p.border)) : null),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: ts(15, FontWeight.w700, p.text)),
            if (description != null) Text(description!, style: ts(13.5, FontWeight.w500, p.text2, height: 1.35)),
          ]),
        ),
        tid(testId, Semantics(label: label, child: Switch(value: value, onChanged: enabled ? onChanged : null))),
      ]),
    );
  }
}

class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.controller, required this.onChanged, required this.placeholder, this.testId, this.loading = false});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? testId;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final field = TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      style: ts(16, FontWeight.w600, p.text),
      decoration: InputDecoration(
        hintText: placeholder,
        prefixIcon: Icon(Icons.search_rounded, color: p.text2),
        suffixIcon: loading
            ? Padding(padding: const EdgeInsets.all(14), child: Semantics(label: 'Searching', child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.text2))))
            : (controller.text.isEmpty
                ? null
                : IconBtn(Icons.close_rounded, tooltip: 'Clear search', onPressed: () {
                    controller.clear();
                    onChanged('');
                  }, testId: testId == null ? null : '$testId-clear', size: 18)),
      ),
    );
    return testId == null ? field : Tid(testId!, child: field);
  }
}

/// A date shown as "Dec 1, 2026"; tapping it opens the date picker.
class DateBox extends StatelessWidget {
  const DateBox({super.key, required this.label, required this.value, required this.testId, required this.onTap, required this.onClear, this.placeholder = 'Any date'});
  final String label;
  final String? value;
  final String placeholder;
  final String testId;
  final VoidCallback onTap, onClear;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shown = value == null ? placeholder : isoToUs(value!);
    return Tid.tap(
      testId,
      child: Semantics(
        button: true,
        label: '$label, $shown',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: InputDecorator(
            decoration: fieldDecoration(
              context,
              label: label,
              suffix: value == null
                  ? Icon(Icons.calendar_month_rounded, color: p.ink, size: 20)
                  : IconButton(tooltip: 'Clear $label', icon: Icon(Icons.close_rounded, color: p.ink, size: 18), onPressed: onClear),
            ),
            child: Text(shown, style: ts(15, FontWeight.w600, value == null ? p.disabled : p.text)),
          ),
        ),
      ),
    );
  }
}

/// Lets only digits through.
final digitsOnly = FilteringTextInputFormatter.digitsOnly;
