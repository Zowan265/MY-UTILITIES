import 'package:flutter/material.dart';

/// Brand accent palettes — matches SmartPay Redesign.dc.html Tweaks panel.
class AccentPalette {
  const AccentPalette({
    required this.id,
    required this.name,
    required this.deep,
    required this.main,
    required this.light,
  });

  final String id;
  final String name;
  final Color deep;
  final Color main;
  final Color light;

  Color get glow => main.withValues(alpha: 0.4);

  List<Color> get gradient => [deep, main];
}

class AccentPalettes {
  AccentPalettes._();

  static const String defaultId = 'turquoise';

  static const List<AccentPalette> all = [
    AccentPalette(
      id: 'turquoise',
      name: 'Turquoise',
      deep: Color(0xFF0F2E2B),
      main: Color(0xFF226D64),
      light: Color(0xFF99E1D9),
    ),
    AccentPalette(
      id: 'indigo',
      name: 'Indigo',
      deep: Color(0xFF4338CA),
      main: Color(0xFF4F46E5),
      light: Color(0xFF6366F1),
    ),
    AccentPalette(
      id: 'violet',
      name: 'Violet',
      deep: Color(0xFF6D28D9),
      main: Color(0xFF7C3AED),
      light: Color(0xFF8B5CF6),
    ),
    AccentPalette(
      id: 'blue',
      name: 'Blue',
      deep: Color(0xFF1D4ED8),
      main: Color(0xFF2563EB),
      light: Color(0xFF3B82F6),
    ),
    AccentPalette(
      id: 'ocean',
      name: 'Ocean',
      deep: Color(0xFF0369A1),
      main: Color(0xFF0284C7),
      light: Color(0xFF0EA5E9),
    ),
    AccentPalette(
      id: 'teal',
      name: 'Teal',
      deep: Color(0xFF0F766E),
      main: Color(0xFF0D9488),
      light: Color(0xFF14B8A6),
    ),
    AccentPalette(
      id: 'emerald',
      name: 'Emerald',
      deep: Color(0xFF047857),
      main: Color(0xFF059669),
      light: Color(0xFF10B981),
    ),
    AccentPalette(
      id: 'amber',
      name: 'Amber',
      deep: Color(0xFFB45309),
      main: Color(0xFFD97706),
      light: Color(0xFFF59E0B),
    ),
    AccentPalette(
      id: 'rose',
      name: 'Rose',
      deep: Color(0xFFBE123C),
      main: Color(0xFFE11D48),
      light: Color(0xFFF43F5E),
    ),
    AccentPalette(
      id: 'crimson',
      name: 'Crimson',
      deep: Color(0xFFB91C1C),
      main: Color(0xFFDC2626),
      light: Color(0xFFEF4444),
    ),
    AccentPalette(
      id: 'slate',
      name: 'Graphite',
      deep: Color(0xFF1E293B),
      main: Color(0xFF334155),
      light: Color(0xFF475569),
    ),
  ];

  static AccentPalette byId(String id) {
    return all.firstWhere(
      (p) => p.id == id,
      orElse: () => all.first,
    );
  }
}
