import 'package:flutter/material.dart';

/// Performance-optimized HorizontalList:
/// - When [height] is provided, uses a lazily virtualized [ListView.separated]
///   (only builds visible items and avoids GPU saveLayer allocations).
/// - When [height] is omitted, falls back to [SingleChildScrollView] + [Wrap]
///   with [Clip.hardEdge] (removing the expensive [Clip.antiAliasWithSaveLayer]).
class HorizontalList extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double? spacing;
  final double? runSpacing;
  final EdgeInsets? padding;
  final ScrollPhysics? physics;
  final bool reverse;
  final ScrollController? controller;
  final double? height;

  final WrapAlignment? wrapAlignment;
  final WrapCrossAlignment? crossAxisAlignment;

  const HorizontalList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.spacing,
    this.runSpacing,
    this.padding,
    this.physics,
    this.controller,
    this.reverse = false,
    this.height,
    this.wrapAlignment,
    this.crossAxisAlignment,
  });

  @override
  Widget build(BuildContext context) {
    if (height != null) {
      return SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: physics ?? const BouncingScrollPhysics(),
          padding: padding ?? const EdgeInsets.all(8),
          reverse: reverse,
          controller: controller,
          itemCount: itemCount,
          separatorBuilder: (_, __) => SizedBox(width: spacing ?? 8),
          itemBuilder: itemBuilder,
        ),
      );
    }

    return SingleChildScrollView(
      physics: physics,
      padding: padding ?? const EdgeInsets.all(8),
      scrollDirection: Axis.horizontal,
      reverse: reverse,
      controller: controller,
      child: Wrap(
        spacing: spacing ?? 8,
        clipBehavior: Clip.hardEdge,
        direction: Axis.horizontal,
        runAlignment: wrapAlignment ?? WrapAlignment.start,
        crossAxisAlignment: crossAxisAlignment ?? WrapCrossAlignment.start,
        runSpacing: runSpacing ?? 8,
        children: List.generate(itemCount, (index) => itemBuilder(context, index)),
      ),
    );
  }
}
