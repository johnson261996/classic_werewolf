import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/game_models.dart';
import '../theme/app_theme.dart';
import 'game_player_widgets.dart';

class RoleRevealOverlay extends StatelessWidget {
  const RoleRevealOverlay({
    super.key,
    required this.role,
    required this.revealed,
    required this.onReveal,
  });

  final PlayerRole role;
  final bool revealed;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Material(
      color: const Color(0xF40C0D17),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'THE CARDS ARE DEALT',
                  style: TextStyle(
                    color: AppTheme.accent,
                    letterSpacing: 2,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your role is secret',
                  style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 22),
                GestureDetector(
                  onTap: onReveal,
                  child: SizedBox(
                    width: 220,
                    height: 220,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(
                            begin: 0,
                            end:
                                math.pi * 8 -
                                (math.pi * 2 / PlayerRole.values.length) *
                                    (role.index + .5),
                          ),
                          duration: const Duration(milliseconds: 3200),
                          curve: Curves.easeOutCubic,
                          builder:
                              (context, angle, child) =>
                                  Transform.rotate(angle: angle, child: child),
                          child: CustomPaint(
                            size: const Size.square(210),
                            painter: RoleWheelPainter(revealed: revealed),
                          ),
                        ),
                        Container(
                          width: 118,
                          height: 118,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF181A2A),
                            border: Border.all(
                              color: AppTheme.nightIndigo.withValues(alpha: .8),
                              width: 2,
                            ),
                            boxShadow: const [
                              BoxShadow(color: Colors.black38, blurRadius: 12),
                            ],
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child:
                                revealed
                                    ? Column(
                                      key: const ValueKey('role-face'),
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          role == PlayerRole.werewolf
                                              ? LucideIcons.pawPrint
                                              : LucideIcons.sparkles,
                                          size: 25,
                                          color: AppTheme.accent,
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          role.label,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ],
                                    )
                                    : const Icon(
                                      LucideIcons.moonStar,
                                      key: ValueKey('role-back'),
                                      size: 42,
                                      color: AppTheme.nightIndigo,
                                    ),
                          ),
                        ),
                        if (revealed)
                          const Positioned(
                            top: 0,
                            child: Icon(
                              Icons.arrow_drop_down,
                              color: AppTheme.accent,
                              size: 30,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (revealed) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: 240,
                    child: Text(
                      role.description,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onReveal,
                    child: const Text(
                      'Tap to reveal',
                      style: TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 19),
                FilledButton(
                  onPressed: revealed ? onReveal : null,
                  child: Text(revealed ? 'I’m ready' : 'Tap the card'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class GameOverOverlay extends StatelessWidget {
  const GameOverOverlay({
    super.key,
    required this.team,
    required this.winner,
    required this.players,
    required this.mvpId,
    required this.onReplay,
  });

  final String? team;
  final String? winner;
  final List<GamePlayer> players;
  final String? mvpId;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Material(
      color: const Color(0xF4080A13),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                const Spacer(),
                const Icon(
                  LucideIcons.trophy,
                  color: AppTheme.accent,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  '$team WIN',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.accent,
                    fontSize: 29,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  winner ?? 'The village has reached its final dawn.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.muted),
                ),
                const SizedBox(height: 17),
                const Text(
                  'THE VILLAGE REMEMBERS',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.5,
                    color: AppTheme.muted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 9),
                Expanded(
                  flex: 3,
                  child: ListView(
                    shrinkWrap: true,
                    children:
                        players
                            .map(
                              (player) => ListTile(
                                dense: true,
                                leading: PlayerAvatar(player: player, size: 38),
                                title: Text(
                                  player.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  player.role?.label ?? 'Unknown',
                                  style: const TextStyle(color: AppTheme.muted),
                                ),
                                trailing:
                                    player.id == mvpId
                                        ? const Icon(
                                          LucideIcons.crown,
                                          color: AppTheme.accent,
                                        )
                                        : null,
                              ),
                            )
                            .toList(),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onReplay,
                    icon: const Icon(LucideIcons.rotateCcw),
                    label: const Text('Play again'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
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

class RoleWheelPainter extends CustomPainter {
  const RoleWheelPainter({required this.revealed});

  final bool revealed;

  static const _colors = [
    Color(0xFF8F455A),
    Color(0xFF4F6F87),
    Color(0xFF665A9D),
    Color(0xFF4F806F),
    Color(0xFF9A7045),
    Color(0xFF695779),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final bounds = Offset.zero & size;
    final sweep = math.pi * 2 / PlayerRole.values.length;
    for (var index = 0; index < PlayerRole.values.length; index++) {
      final start = -math.pi / 2 + sweep * index;
      final segment =
          Path()
            ..moveTo(center.dx, center.dy)
            ..arcTo(bounds, start, sweep, false)
            ..close();
      canvas.drawPath(
        segment,
        Paint()
          ..color = _colors[index]
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        segment,
        Paint()
          ..color = const Color(0xFFE6D9B6).withValues(alpha: .5)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );

      if (revealed) {
        final angle = start + sweep / 2;
        final radius = size.width * .34;
        final label = TextPainter(
          text: TextSpan(
            text: PlayerRole.values[index].label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 8,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: 50);
        label.paint(
          canvas,
          Offset(
            center.dx + math.cos(angle) * radius - label.width / 2,
            center.dy + math.sin(angle) * radius - label.height / 2,
          ),
        );
      }
    }
    canvas.drawCircle(
      center,
      size.width / 2 - 1,
      Paint()
        ..color = const Color(0xFFE6D9B6)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(RoleWheelPainter oldDelegate) =>
      oldDelegate.revealed != revealed;
}
