// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';

/// Maximum readable width for form/list content on tablets and foldables.
const double kContentMaxWidth = 760;
const double kFormMaxWidth = 620;
const double kLivePanelMaxWidth = 640;

/// Centers and width-limits a child so wide screens (tablets, unfolded
/// foldables) keep a comfortable reading column while phones stay full width.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = kContentMaxWidth,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// True on very narrow (folded flip phones) or short (landscape phones) screens.
bool isCompactLiveLayout(BoxConstraints constraints) =>
    constraints.maxHeight < 620 || constraints.maxWidth < 360;
