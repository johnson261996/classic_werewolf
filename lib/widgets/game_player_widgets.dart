import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/game_models.dart';
import '../theme/app_theme.dart';

class PlayerSeat extends StatelessWidget {
  const PlayerSeat({
    super.key,
    required this.player,
    required this.seat,
    required this.isSelf,
    required this.selected,
    required this.selectable,
    required this.showRole,
    required this.isMvp,
    required this.onTap,
  });

  final GamePlayer player;
  final int seat;
  final bool isSelf;
  final bool selected;
  final bool selectable;
  final bool showRole;
  final bool isMvp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: selectable ? onTap : null,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      padding: const EdgeInsets.fromLTRB(6, 7, 6, 6),
      decoration: BoxDecoration(
        color:
            selected
                ? const Color(0xFF514669)
                : Colors.white.withValues(alpha: player.alive ? .075 : .035),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              selected
                  ? AppTheme.accent
                  : player.isSpeaking
                  ? const Color(0xFF51D5A7)
                  : isSelf
                  ? AppTheme.nightIndigo.withValues(alpha: .65)
                  : Colors.white.withValues(alpha: .08),
          width: selected || player.isSpeaking ? 2 : 1,
        ),
        boxShadow:
            player.isSpeaking
                ? [
                  BoxShadow(
                    color: const Color(0xFF51D5A7).withValues(alpha: .26),
                    blurRadius: 13,
                  ),
                ]
                : null,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .24),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  '$seat',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.muted,
                  ),
                ),
              ),
              const Spacer(),
              if (player.isBot)
                const Icon(LucideIcons.bot, size: 12, color: AppTheme.muted),
              if (player.voteCount > 0)
                Container(
                  margin: const EdgeInsets.only(left: 3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE78391),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${player.voteCount}',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              if (!player.alive)
                const Icon(LucideIcons.ghost, size: 14, color: AppTheme.muted),
            ],
          ),
          const Spacer(),
          AnimatedScale(
            duration: const Duration(milliseconds: 240),
            scale: selected ? 1.08 : 1,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 480),
              transitionBuilder:
                  (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: .7,
                        end: 1,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
              child: PlayerAvatar(
                key: ValueKey(player.alive),
                player: player,
                size: 56,
                speaking: player.isSpeaking,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            player.name + (isSelf ? ' · YOU' : ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: player.alive ? Colors.white : AppTheme.muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            showRole
                ? player.role?.label ?? 'Unknown'
                : player.alive
                ? (player.isHost ? 'HOST' : 'IN VILLAGE')
                : 'ELIMINATED',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 8,
              letterSpacing: .55,
              color:
                  showRole && player.role == PlayerRole.werewolf
                      ? const Color(0xFFE78691)
                      : AppTheme.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (isMvp)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.crown, size: 12, color: AppTheme.accent),
            )
          else
            const Spacer(),
        ],
      ),
    ),
  );
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.player,
    required this.size,
    this.speaking = false,
  });

  final GamePlayer player;
  final double size;
  final bool speaking;

  @override
  Widget build(BuildContext context) {
    final seed = player.avatarSeed;
    final colors = [
      '#4C6C88',
      '#68567E',
      '#527C73',
      '#8A5E63',
      '#566A9A',
      '#887445',
    ];
    final skin = ['#F3C9A5', '#B87D63', '#E4AA86', '#D99875'][seed.abs() % 4];
    final primary = colors[seed.abs() % colors.length];
    final hair = colors[(seed.abs() + 2) % colors.length];
    final svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop stop-color="$primary"/><stop offset="1" stop-color="#23263C"/></linearGradient></defs>
  <circle cx="50" cy="50" r="49" fill="url(#bg)"/>
  <path d="M12 100c2-22 16-32 38-32s36 10 38 32" fill="$hair"/>
  <path d="M27 43c0-22 10-32 24-32 17 0 24 13 24 31v13H27z" fill="$hair"/>
  <ellipse cx="50" cy="51" rx="23" ry="28" fill="$skin"/>
  <path d="M29 40c7-5 12-15 16-22 7 11 15 15 26 17-2-16-10-25-24-25-13 0-23 11-25 29z" fill="$hair"/>
  <ellipse cx="41" cy="50" rx="2.4" ry="3" fill="#26263A"/>
  <ellipse cx="59" cy="50" rx="2.4" ry="3" fill="#26263A"/>
  <path d="M43 63q7 6 14 0" fill="none" stroke="#9D5961" stroke-width="2.5" stroke-linecap="round"/>
  <circle cx="33" cy="59" r="4" fill="#EA8790" opacity=".38"/>
  <circle cx="67" cy="59" r="4" fill="#EA8790" opacity=".38"/>
  ${seed % 2 == 0 ? '<path d="M27 42l-7-13 14 4M73 42l7-13-14 4" fill="$primary" stroke="$hair" stroke-width="3"/>' : ''}
  ${player.role == PlayerRole.werewolf ? '<path d="M40 49l3 2-3 2M60 49l-3 2 3 2" fill="none" stroke="#E9A3AF" stroke-width="2"/>' : ''}
</svg>
''';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size + (speaking ? 5 : 0),
      height: size + (speaking ? 5 : 0),
      padding: EdgeInsets.all(speaking ? 2 : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: speaking ? const Color(0xFF52D5A7) : Colors.transparent,
          width: 2,
        ),
        boxShadow:
            speaking
                ? [
                  BoxShadow(
                    color: const Color(0xFF52D5A7).withValues(alpha: .4),
                    blurRadius: 10,
                  ),
                ]
                : null,
      ),
      child: ClipOval(
        child: Opacity(
          opacity: player.alive ? 1 : .45,
          child: SvgPicture.string(svg, width: size, height: size),
        ),
      ),
    );
  }
}
