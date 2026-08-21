import 'package:flutter/material.dart';

import '../../../theme/nocturne.dart';
import '../../../widgets/focusable.dart';

/// The frame every setup screen sits in: a step counter, a heading, the body,
/// and a line at the foot saying what the remote does.
class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    required this.title,
    required this.child,
    this.step,
    this.totalSteps,
    this.subtitle,
    this.hint,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  /// 1-based; omitted on screens that are not part of the count.
  final int? step;
  final int? totalSteps;

  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.px(120),
            context.px(64),
            context.px(120),
            context.px(48),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (step != null && totalSteps != null) ...[
                _Steps(current: step!, total: totalSteps!),
                SizedBox(height: context.px(28)),
              ],
              Text(
                title,
                style: TextStyle(
                  fontSize: context.sp(46),
                  height: 1.15,
                  fontWeight: FontWeight.w500,
                  color: Nocturne.text,
                ),
              ),
              if (subtitle != null) ...[
                SizedBox(height: context.px(14)),
                SizedBox(
                  width: context.px(1100),
                  child: Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: context.sp(20),
                      height: 1.5,
                      color: Nocturne.neutral400,
                    ),
                  ),
                ),
              ],
              SizedBox(height: context.px(36)),
              Expanded(child: child),
              if (hint != null) ...[
                SizedBox(height: context.px(16)),
                Text(
                  hint!,
                  style: TextStyle(
                    fontSize: context.sp(14),
                    color: Nocturne.neutral700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Short accent marks, one per step — the design's rules fade, its marks stay
/// solid.
class _Steps extends StatelessWidget {
  const _Steps({required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          Container(
            width: context.px(i == current ? 34 : 18),
            height: context.px(3),
            color: i <= current ? context.accent : Nocturne.neutral800,
          ),
          SizedBox(width: context.px(8)),
        ],
        SizedBox(width: context.px(10)),
        Text(
          '$current / $total',
          style: TextStyle(
            fontSize: context.sp(14),
            letterSpacing: context.px(2),
            color: Nocturne.neutral600,
          ),
        ),
      ],
    );
  }
}

/// One answer: a heading, a sentence saying what it means, and nothing hidden
/// behind it.
class ChoiceTile extends StatefulWidget {
  const ChoiceTile({
    required this.title,
    required this.description,
    required this.onSelect,
    this.autofocus = false,
    this.icon,
    this.note,
    super.key,
  });

  final String title;
  final String description;
  final VoidCallback onSelect;
  final bool autofocus;
  final IconData? icon;

  /// A caveat worth reading before choosing, drawn apart from the description.
  final String? note;

  @override
  State<ChoiceTile> createState() => _ChoiceTileState();
}

class _ChoiceTileState extends State<ChoiceTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: context.px(12)),
      child: Focusable(
        autofocus: widget.autofocus,
        scaleOnFocus: 1,
        onSelect: widget.onSelect,
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (focused) revealOnFocus(context, alignment: 0.2);
        },
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: context.px(28),
            vertical: context.px(22),
          ),
          decoration: BoxDecoration(
            color: _focused ? context.accentTint : context.surface,
            border: Border.all(
              color: _focused ? context.accent : Nocturne.neutral800,
              width: context.px(1),
            ),
            borderRadius: BorderRadius.circular(context.px(Nocturne.radius)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: context.px(26),
                  color: _focused ? context.accent : Nocturne.neutral600,
                ),
                SizedBox(width: context.px(18)),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: context.sp(24),
                        color: Nocturne.text,
                      ),
                    ),
                    SizedBox(height: context.px(6)),
                    Text(
                      widget.description,
                      style: TextStyle(
                        fontSize: context.sp(17),
                        height: 1.45,
                        color: Nocturne.neutral400,
                      ),
                    ),
                    if (widget.note != null) ...[
                      SizedBox(height: context.px(8)),
                      Text(
                        widget.note!,
                        style: TextStyle(
                          fontSize: context.sp(15),
                          height: 1.4,
                          color: context.accentSoft,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
