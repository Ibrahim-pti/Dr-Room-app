import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared safe-area and viewport helpers so sheets, floating bars, overlays,
/// and scrollable lists clear Android 3-button / gesture navigation bars as
/// well as iOS home indicators and on-screen keyboards consistently.
class AppInsets {
  const AppInsets._();

  /// Computes bottom padding for content sitting inside an edge-to-edge modal
  /// sheet or pinned bottom container.
  ///
  /// Uses `viewPadding.bottom` (so intermediate widgets that strip
  /// `MediaQuery.padding` cannot collapse the hardware bar inset) minus any
  /// active keyboard `viewInsets.bottom` so there is never an empty gap above
  /// an open keyboard.
  static double bottomBarClearance(
    BuildContext context, {
    double extra = 20.0,
    bool includeKeyboard = true,
  }) {
    final mq = MediaQuery.of(context);
    final keyboard = includeKeyboard ? mq.viewInsets.bottom : 0.0;
    final systemBar = math.max(0.0, mq.viewPadding.bottom - mq.viewInsets.bottom);
    return keyboard + systemBar + extra;
  }

  /// Computes bottom `Positioned` offset for floating bottom nav bars, action
  /// pills, and map overlay cards so they hover cleanly above Android's 48dp
  /// navigation bar or iOS's home indicator.
  static double floatingBottomOffset(
    BuildContext context, {
    double fallback = 16.0,
    double extraAboveBar = 10.0,
  }) {
    final systemBar = MediaQuery.viewPaddingOf(context).bottom;
    return systemBar > 0 ? systemBar + extraAboveBar : fallback;
  }

  /// Computes list/scroll bottom padding so the final card clears the system
  /// navigation bar cleanly.
  static double scrollableBottomClearance(
    BuildContext context, {
    double extra = 24.0,
  }) {
    return MediaQuery.viewPaddingOf(context).bottom + extra;
  }

  /// Computes a responsive maximum sheet height that respects both the target
  /// [ratio] and top system status bar height on compact phones.
  static double sheetMaxHeight(
    BuildContext context, {
    double ratio = 0.88,
    double topGap = 12.0,
  }) {
    final mq = MediaQuery.of(context);
    final height = mq.size.height;
    final safeAvailable = math.max(200.0, height - mq.viewPadding.top - topGap);
    return math.min(height * ratio, safeAvailable);
  }
}

/// Drop-in replacement for [showModalBottomSheet] that enforces `useSafeArea`,
/// `isScrollControlled: true`, transparent modal chrome, and a wrapper with
/// [AppBottomSheetContainer] when needed.
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor = Colors.transparent,
  Color? barrierColor,
  double? maxHeightRatio,
  ShapeBorder? shape,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor,
    shape: shape,
    constraints: maxHeightRatio == null
        ? null
        : BoxConstraints(
            maxHeight: AppInsets.sheetMaxHeight(context, ratio: maxHeightRatio),
          ),
    builder: builder,
  );
}

/// Standard rounded bottom-sheet shell whose background reaches the bottom
/// screen edge while its inner content safely clears Android's system nav bar,
/// iPhone's home indicator, and the software keyboard.
class AppBottomSheetContainer extends StatelessWidget {
  final Widget child;
  final double maxHeightRatio;
  final double horizontalPadding;
  final double topPadding;
  final double extraBottomPadding;
  final double topRadius;
  final Color? backgroundColor;
  final bool scrollable;
  final bool showDragHandle;
  final bool includeKeyboardInset;

  const AppBottomSheetContainer({
    super.key,
    required this.child,
    this.maxHeightRatio = 0.86,
    this.horizontalPadding = 20.0,
    this.topPadding = 14.0,
    this.extraBottomPadding = 22.0,
    this.topRadius = 24.0,
    this.backgroundColor,
    this.scrollable = true,
    this.showDragHandle = true,
    this.includeKeyboardInset = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        backgroundColor ?? (isDark ? const Color(0xFF1E293B) : Colors.white);
    final handleColor =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    final bottomPad = AppInsets.bottomBarClearance(
      context,
      extra: extraBottomPadding,
      includeKeyboard: includeKeyboardInset,
    );

    final Widget content = scrollable
        ? Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: child,
            ),
          )
        : child;

    return Container(
      constraints: BoxConstraints(
        maxHeight: AppInsets.sheetMaxHeight(context, ratio: maxHeightRatio),
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
      ),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topPadding,
        horizontalPadding,
        bottomPad,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDragHandle) ...[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: handleColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          content,
        ],
      ),
    );
  }
}

/// Ensures any bottom-sheet child container that already owns its own card
/// decoration still respects Android/iOS bottom safe insets and keyboards.
class AppSheetBottomSafePadding extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry basePadding;
  final bool includeKeyboardInset;

  const AppSheetBottomSafePadding({
    super.key,
    required this.child,
    this.basePadding = EdgeInsets.zero,
    this.includeKeyboardInset = true,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = basePadding.resolve(Directionality.of(context));
    final bottom = AppInsets.bottomBarClearance(
      context,
      extra: resolved.bottom,
      includeKeyboard: includeKeyboardInset,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        resolved.left,
        resolved.top,
        resolved.right,
        bottom,
      ),
      child: child,
    );
  }
}
