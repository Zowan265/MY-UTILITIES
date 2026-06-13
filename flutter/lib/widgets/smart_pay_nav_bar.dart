import 'dart:ui';
import 'package:flutter/material.dart';

/// WhatsApp-style liquid-glass bottom nav with sliding orb indicator.
class SmartPayNavBar extends StatelessWidget {
  final int currentIndex;
  final double tabPosition;
  final ValueChanged<int> onTap;
  final VoidCallback onPayTap;
  final ValueChanged<int>? onSwipeTab;

  const SmartPayNavBar({
    super.key,
    required this.currentIndex,
    required this.tabPosition,
    required this.onTap,
    required this.onPayTap,
    this.onSwipeTab,
  });

  static const _barHeight = 58.0;
  static const _horizontalMargin = 12.0;
  static const _bottomMargin = 8.0;
  static const _slotCount = 6;
  static const _orbSize = 44.0;
  static const _tabSlotHeight = 44.0;

  static const _items = [
    _NavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
    _NavItem(icon: Icons.apps_rounded, activeIcon: Icons.apps_rounded, label: 'Services'),
    _NavItem(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Bills'),
    _NavItem(icon: Icons.support_agent_outlined, activeIcon: Icons.support_agent_rounded, label: 'Requests'),
    _NavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
  ];

  /// Tab scroll position → visual slot (Pay occupies slot 2).
  static double visualSlotForTab(double tabIndex) =>
      tabIndex < 2 ? tabIndex : tabIndex + 1;

  static double totalHeight(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return _barHeight + _bottomMargin + (bottomInset > 0 ? bottomInset : _bottomMargin);
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 120) return;
    final next = velocity < 0
        ? (currentIndex + 1).clamp(0, _items.length - 1)
        : (currentIndex - 1).clamp(0, _items.length - 1);
    if (next != currentIndex) {
      (onSwipeTab ?? onTap)(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final navBottom = bottomInset > 0 ? bottomInset : _bottomMargin;
    final activeSlot = visualSlotForTab(tabPosition);

    return Padding(
      padding: EdgeInsets.fromLTRB(_horizontalMargin, 0, _horizontalMargin, navBottom),
      child: GestureDetector(
        onHorizontalDragEnd: _handleHorizontalDragEnd,
        child: _WhatsAppGlassShell(
          height: _barHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / _slotCount;
              final orbLeft = activeSlot * slotWidth + (slotWidth - _orbSize) / 2;
              const orbTop = 4.0;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: orbLeft,
                    top: orbTop,
                    width: _orbSize,
                    height: _orbSize,
                    child: const _LiquidOrb(),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _NavTab(
                        item: _items[0],
                        active: currentIndex == 0,
                        onTap: () => onTap(0),
                      ),
                      _NavTab(
                        item: _items[1],
                        active: currentIndex == 1,
                        onTap: () => onTap(1),
                      ),
                      _PayNavItem(onTap: onPayTap),
                      _NavTab(
                        item: _items[2],
                        active: currentIndex == 2,
                        onTap: () => onTap(2),
                      ),
                      _NavTab(
                        item: _items[3],
                        active: currentIndex == 3,
                        onTap: () => onTap(3),
                      ),
                      _NavTab(
                        item: _items[4],
                        active: currentIndex == 4,
                        onTap: () => onTap(4),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Dark frosted floating capsule — WhatsApp liquid glass base.
class _WhatsAppGlassShell extends StatelessWidget {
  const _WhatsAppGlassShell({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(29),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(29),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF2A2A2E).withValues(alpha: 0.72),
                const Color(0xFF1C1C1E).withValues(alpha: 0.88),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
              width: 0.6,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.38),
                blurRadius: 24,
                offset: const Offset(0, 10),
                spreadRadius: -6,
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Top specular highlight
              Positioned(
                top: 0,
                left: 24,
                right: 24,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.3),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              // Subtle inner vignette
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(29),
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.8),
                      radius: 1.6,
                      colors: [
                        Colors.white.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Refractive liquid orb — slides behind the active tab icon.
class _LiquidOrb extends StatelessWidget {
  const _LiquidOrb();

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: CustomPaint(
        painter: _LiquidOrbPainter(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.22),
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.02),
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidOrbPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 1;

    // Iridescent chromatic ring
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..shader = SweepGradient(
        colors: [
          const Color(0xFF00E5FF).withValues(alpha: 0.55),
          const Color(0xFFE040FB).withValues(alpha: 0.45),
          const Color(0xFFFFEB3B).withValues(alpha: 0.4),
          const Color(0xFF69F0AE).withValues(alpha: 0.45),
          const Color(0xFF00E5FF).withValues(alpha: 0.55),
        ],
        stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, ringPaint);

    // Soft outer glow
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.white.withValues(alpha: 0.06)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(center, radius + 1, glowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PayNavItem extends StatelessWidget {
  const _PayNavItem({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: SmartPayNavBar._tabSlotHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: Icon(
                    Icons.bolt_rounded,
                    color: Colors.white.withValues(alpha: 0.92),
                    size: 15,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'Pay',
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.0,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.active,
    required this.onTap,
  });

  final _NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = active
        ? Colors.white
        : Colors.white.withValues(alpha: 0.45);
    final labelColor = active
        ? Colors.white
        : Colors.white.withValues(alpha: 0.45);

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: SmartPayNavBar._tabSlotHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 24,
                child: Center(
                  child: AnimatedScale(
                    scale: active ? 1.05 : 1.0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      active ? item.activeIcon : item.icon,
                      size: 22,
                      color: iconColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  height: 1.0,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: labelColor,
                  letterSpacing: 0.05,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}
