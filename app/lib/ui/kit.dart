import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// DriveAssist widget kit: Karwahi components (page bar, cards, rows, chips,
/// tabs, checkbox cards, bottom sheets, top toasts, empty states, skeletons)
/// drawn with the sharp identity: no rounded corners.

// ---------------------------------------------------------------------------
// Page

/// A page: bar (optional back button, title, actions) over a scrolling body.
class DPage extends StatelessWidget {
  const DPage({
    super.key,
    required this.title,
    this.back = true,
    this.actions = const [],
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(kGutter, 4, kGutter, 32),
  });

  final String title;
  final bool back;
  final List<Widget> actions;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            DBar(title: title, back: back, actions: actions),
            Expanded(
              child: ListView(padding: padding, children: children),
            ),
          ],
        ),
      ),
    );
  }
}

class DBar extends StatelessWidget {
  const DBar({super.key, required this.title, this.back = true, this.actions = const []});
  final String title;
  final bool back;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(kGutter, 8, kGutter, 12),
      child: Row(
        children: [
          if (back) ...[
            DIconBtn(icon: LucideIcons.arrowLeft, tooltip: 'Back', onPressed: () => Navigator.of(context).maybePop()),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              title,
              style: dText(DFs.h3, weight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

/// Square 44px icon button: white, 1px border, brand-dark icon.
class DIconBtn extends StatelessWidget {
  const DIconBtn({super.key, required this.icon, required this.tooltip, this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const RoundedRectangleBorder(side: BorderSide(color: DColors.border)),
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: DColors.sfd)),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Buttons

/// Labelled button, 48px tall, square. [filled] for the one primary action.
class DButton extends StatelessWidget {
  const DButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.filled = false,
    this.busy = false,
    this.danger = false,
    this.expand = true,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool filled;
  final bool busy;
  final bool danger;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final accent = danger ? DColors.error : DColors.sfd;
    final fg = filled ? Colors.white : accent;
    final enabled = onPressed != null && !busy;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        else if (icon != null)
          Icon(icon, size: 18, color: fg),
        if (busy || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: dText(DFs.bodyLg, weight: FontWeight.w500, color: fg),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Opacity(
      opacity: enabled || busy ? 1 : .5,
      child: Material(
        color: filled ? accent : Colors.white,
        shape: RoundedRectangleBorder(side: filled ? BorderSide.none : BorderSide(color: accent, width: 1.5)),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Center(widthFactor: expand ? null : 1, child: content),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cards and rows

/// White card, 1px border, no shadow, square corners.
class DCard extends StatelessWidget {
  const DCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color = Colors.white,
    this.borderColor = DColors.border,
    this.accentLeft,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color color;
  final Color borderColor;

  /// Optional 4px bar on the left edge.
  final Color? accentLeft;

  @override
  Widget build(BuildContext context) {
    Widget body = Padding(padding: padding, child: child);
    if (accentLeft != null) {
      body = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accentLeft!, width: 4)),
        ),
        child: body,
      );
    }
    return Material(
      color: color,
      shape: RoundedRectangleBorder(side: BorderSide(color: borderColor)),
      clipBehavior: Clip.hardEdge,
      child: InkWell(onTap: onTap, onLongPress: onLongPress, child: body),
    );
  }
}

/// Square icon well: tinted background, coloured icon.
class DWell extends StatelessWidget {
  const DWell({super.key, required this.icon, this.color = DColors.sfd, this.background = DColors.sfl, this.size = 40});
  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      color: background,
      alignment: Alignment.center,
      child: Icon(icon, size: size * .45, color: color),
    );
  }
}

/// One card per row: well · title and sub line · trailing · chevron.
class DRow extends StatelessWidget {
  const DRow({
    super.key,
    required this.leading,
    required this.title,
    this.sub,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.chevron = true,
  });

  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    return DCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: dText(DFs.bodyLg, weight: FontWeight.w500),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (sub != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub!,
                      style: dText(DFs.sm, color: DColors.muted2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron) ...[
              const SizedBox(width: 6),
              const Icon(LucideIcons.chevronRight, size: 18, color: DColors.muted2),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small square tag.
class DBadge extends StatelessWidget {
  const DBadge(this.text, {super.key, this.color = DColors.sfd, this.background = DColors.sfl});
  const DBadge.success(this.text, {super.key}) : color = DColors.success, background = DColors.successBg;
  const DBadge.warning(this.text, {super.key}) : color = DColors.warning, background = DColors.warningBg;
  const DBadge.error(this.text, {super.key}) : color = DColors.error, background = DColors.errorBg;
  const DBadge.neutral(this.text, {super.key}) : color = DColors.neutral, background = DColors.neutralBg;

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      color: background,
      child: Text(
        text,
        style: dText(DFs.xs, weight: FontWeight.w600, color: color),
      ),
    );
  }
}

/// Section heading with an optional count on the right.
class DSectionHead extends StatelessWidget {
  const DSectionHead(this.title, {super.key, this.count, this.top = 20});
  final String title;
  final int? count;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: dText(DFs.title, weight: FontWeight.w600)),
          ),
          if (count != null) Text('$count', style: dText(DFs.sm, color: DColors.muted2)),
        ],
      ),
    );
  }
}

/// Field label above a control.
class DLabel extends StatelessWidget {
  const DLabel(this.text, {super.key, this.top = 16});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 6),
    child: Text(text, style: dText(DFs.sm, weight: FontWeight.w500)),
  );
}

/// Helper line under a control.
class DHelp extends StatelessWidget {
  const DHelp(this.text, {super.key, this.top = 5});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Text(text, style: dText(DFs.xs, color: DColors.muted2, height: 1.4)),
  );
}

/// Progress bar on the track colour, square ends.
class DBar8 extends StatelessWidget {
  const DBar8({super.key, required this.value, this.height = 8});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Container(color: DColors.track),
            AnimatedContainer(
              duration: DMotion.base,
              curve: DMotion.easeOut,
              width: box.maxWidth * value.clamp(0, 1),
              color: DColors.sf,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Selection controls

/// Square tabs that switch what the screen shows.
class DTabs extends StatelessWidget {
  const DTabs({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: DColors.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                child: InkWell(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: DMotion.fast,
                    height: 44,
                    alignment: Alignment.center,
                    color: i == index ? DColors.sfd : Colors.transparent,
                    child: Text(
                      labels[i],
                      style: dText(DFs.body, weight: FontWeight.w500, color: i == index ? Colors.white : DColors.muted),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A chip that picks a value. 44px tall, square.
class DChip extends StatelessWidget {
  const DChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? DColors.sfl : Colors.white,
        shape: RoundedRectangleBorder(side: BorderSide(color: selected ? DColors.sf : DColors.border)),
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: dText(
                  DFs.body,
                  weight: selected ? FontWeight.w500 : FontWeight.w400,
                  color: selected ? DColors.sfd : DColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Yes/no option as a checkbox card (never a switch). Box on the left.
class DCheckCard extends StatelessWidget {
  const DCheckCard({super.key, required this.title, this.sub, required this.value, required this.onChanged});
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      child: DCard(
        padding: const EdgeInsets.all(14),
        borderColor: value ? DColors.sf : DColors.border,
        accentLeft: value ? DColors.sf : null,
        onTap: () => onChanged(!value),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: DMotion.fast,
              width: 22,
              height: 22,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                color: value ? DColors.sfd : Colors.white,
                border: Border.all(color: value ? DColors.sfd : DColors.fieldBorder, width: 1.5),
              ),
              child: value ? const Icon(LucideIcons.check, size: 15, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: dText(DFs.bodyLg, weight: FontWeight.w500)),
                  if (sub != null) ...[
                    const SizedBox(height: 3),
                    Text(sub!, style: dText(DFs.sm, color: DColors.muted2, height: 1.4)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 48px square text field.
class DField extends StatelessWidget {
  const DField({
    super.key,
    required this.controller,
    this.onChanged,
    this.obscure = false,
    this.keyboardType,
    this.hint,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool obscure;
  final TextInputType? keyboardType;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    const side = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: DColors.fieldBorder),
    );
    return SizedBox(
      height: 48,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        obscureText: obscure,
        keyboardType: keyboardType,
        style: dText(DFs.bodyLg),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: dText(DFs.bodyLg, color: DColors.muted2),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          border: side,
          enabledBorder: side,
          focusedBorder: side.copyWith(borderSide: const BorderSide(color: DColors.sf, width: 1.5)),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Empty and loading

class DEmpty extends StatelessWidget {
  const DEmpty({super.key, required this.icon, required this.title, required this.line, this.action});
  final IconData icon;
  final String title;
  final String line;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
      child: Column(
        children: [
          DWell(icon: icon, size: 56),
          const SizedBox(height: 12),
          Text(
            title,
            style: dText(DFs.title, weight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            line,
            style: dText(DFs.body, color: DColors.muted2, height: 1.45),
            textAlign: TextAlign.center,
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// Placeholder rows while a list loads.
class DSkeleton extends StatefulWidget {
  const DSkeleton({super.key, this.rows = 2, this.height = 64});
  final int rows;
  final double height;

  @override
  State<DSkeleton> createState() => _DSkeletonState();
}

class _DSkeletonState extends State<DSkeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Column(
      children: [
        for (var i = 0; i < widget.rows; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == widget.rows - 1 ? 0 : 10),
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = still ? .5 : _c.value;
                return Container(
                  height: widget.height,
                  decoration: BoxDecoration(
                    border: Border.all(color: DColors.border),
                    gradient: LinearGradient(
                      begin: Alignment(-1 + 3 * t - 1, 0),
                      end: Alignment(1 + 3 * t - 1, 0),
                      colors: const [Colors.white, DColors.sfl, Colors.white],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom sheets

/// Every popup is a bottom sheet: drag handle, no ✕, violet top rule.
Future<T?> showDSheet<T>(BuildContext context, {required WidgetBuilder builder, bool dismissible = true}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    useSafeArea: true,
    builder: (context) => Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: DColors.sf, width: 3)),
      ),
      padding: EdgeInsets.fromLTRB(kGutter, 10, kGutter, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, color: DColors.fieldBorder)),
            const SizedBox(height: 14),
            Flexible(child: SingleChildScrollView(child: builder(context))),
          ],
        ),
      ),
    ),
  );
}

/// Sheet body: optional icon well, title, message.
class DSheetBody extends StatelessWidget {
  const DSheetBody({super.key, required this.title, this.message, this.icon, this.danger = false, this.extra});
  final String title;
  final String? message;
  final IconData? icon;
  final bool danger;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          DWell(
            icon: icon!,
            size: 56,
            color: danger ? DColors.error : DColors.sfd,
            background: danger ? DColors.errorBg : DColors.sfl,
          ),
          const SizedBox(height: 12),
        ],
        Text(title, style: dText(DFs.h3, weight: FontWeight.w600)),
        if (message != null) ...[
          const SizedBox(height: 6),
          Text(message!, style: dText(DFs.body, color: DColors.muted, height: 1.5)),
        ],
        ?extra,
      ],
    );
  }
}

/// Primary first, then the second choice, stacked full width.
class DSheetFooter extends StatelessWidget {
  const DSheetFooter({
    super.key,
    required this.primary,
    required this.onPrimary,
    this.secondary = 'Cancel',
    required this.onSecondary,
    this.danger = false,
  });

  final String primary;
  final VoidCallback onPrimary;
  final String secondary;
  final VoidCallback onSecondary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DButton(label: primary, filled: true, danger: danger, onPressed: onPrimary),
          const SizedBox(height: 10),
          DButton(label: secondary, onPressed: onSecondary),
        ],
      ),
    );
  }
}

/// Confirm as a bottom sheet. Returns true for the primary action.
Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  String? message,
  required String okText,
  String cancelText = 'Cancel',
  IconData? icon,
  bool danger = false,
  bool dismissible = true,
}) async {
  final ok = await showDSheet<bool>(
    context,
    dismissible: dismissible,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DSheetBody(title: title, message: message, icon: icon, danger: danger),
        DSheetFooter(
          primary: okText,
          secondary: cancelText,
          danger: danger,
          onPrimary: () => Navigator.pop(context, true),
          onSecondary: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  return ok ?? false;
}

// ---------------------------------------------------------------------------
// Toast

/// Toast at the top of the screen, with ✕ and a 3 s countdown line. A message
/// starting with Couldn't / Can't / Failed / Error shows as an error.
void toast(BuildContext context, String message, {IconData? icon}) => _Toast.show(context, message, icon: icon);

abstract final class _Toast {
  static OverlayEntry? _entry;

  static void show(BuildContext context, String message, {IconData? icon}) {
    _entry?.remove();
    _entry = null;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final error = RegExp(r"^(Couldn't|Can't|Cannot|Failed|Error|Unable)").hasMatch(message);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastView(
        message: message,
        icon: icon ?? (error ? LucideIcons.circleAlert : LucideIcons.circleCheck),
        error: error,
        onDone: () {
          if (_entry == entry) {
            entry.remove();
            _entry = null;
          }
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({required this.message, required this.icon, required this.error, required this.onDone});
  final String message;
  final IconData icon;
  final bool error;
  final VoidCallback onDone;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView> with TickerProviderStateMixin {
  late final _life = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  late final _slide = AnimationController(vsync: this, duration: DMotion.base);
  Timer? _hold;

  @override
  void initState() {
    super.initState();
    _slide.forward();
    _life.forward().whenComplete(_close);
  }

  Future<void> _close() async {
    if (!mounted) return;
    await _slide.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _hold?.cancel();
    _life.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 12;
    final edge = widget.error ? DColors.error : DColors.border;
    final iconColor = widget.error ? DColors.error : DColors.success;
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, -1.4),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: _slide, curve: DMotion.easeOut)),
        child: Material(
          color: Colors.white,
          elevation: 0,
          child: GestureDetector(
            onTapDown: (_) => _life.stop(),
            onTapUp: (_) => _life.forward().whenComplete(_close),
            onTapCancel: () => _life.forward().whenComplete(_close),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: edge),
                boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8))],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Row(
                      children: [
                        Icon(widget.icon, size: 18, color: iconColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(widget.message, style: dText(DFs.sm, height: 1.35)),
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'Close',
                          child: InkWell(
                            onTap: _close,
                            child: const SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(LucideIcons.x, size: 16, color: DColors.muted2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _life,
                    builder: (context, _) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: 1 - _life.value,
                        child: Container(height: 2, color: widget.error ? DColors.error : DColors.sf),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
