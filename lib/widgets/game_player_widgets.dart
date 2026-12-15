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
    this.isPackVote = false,
    this.isProtected = false,
    required this.showRole,
    required this.isMvp,
    required this.onTap,
  });

  final GamePlayer player;
  final int seat;
  final bool isSelf;
  final bool selected;
  final bool selectable;
  final bool isPackVote;
  final bool isProtected;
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
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color:
                        isPackVote
                            ? const Color(0xFF9B4057)
                            : const Color(0xFFE78391),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        isPackVote
                            ? Border.all(
                              color: const Color(0xFFFFB4BD),
                              width: 1,
                            )
                            : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isPackVote) ...[
                        const Icon(
                          LucideIcons.pawPrint,
                          size: 10,
                          color: Color(0xFFFFE3E6),
                        ),
                        const SizedBox(width: 3),
                      ],
                      Text(
                        '${player.voteCount}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!player.alive)
                const Icon(LucideIcons.ghost, size: 14, color: AppTheme.muted),
            ],
          ),
          const Spacer(),
          _PlayerEliminationEffect(
            alive: player.alive,
            isProtected: isProtected,
            child: AnimatedScale(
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
          if (isProtected)
            const Text(
              'PROTECTED TONIGHT',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8,
                letterSpacing: .35,
                color: Color(0xFF79E0C0),
                fontWeight: FontWeight.w900,
              ),
            )
          else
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

class _PlayerEliminationEffect extends StatefulWidget {
  const _PlayerEliminationEffect({
    required this.alive,
    required this.isProtected,
    required this.child,
  });

  final bool alive;
  final bool isProtected;
  final Widget child;

  @override
  State<_PlayerEliminationEffect> createState() =>
      _PlayerEliminationEffectState();
}

class _PlayerEliminationEffectState extends State<_PlayerEliminationEffect>
    with TickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  late final AnimationController _protectionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didUpdateWidget(covariant _PlayerEliminationEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alive && !widget.alive) {
      _controller.forward(from: 0);
    }
    if (!oldWidget.isProtected && widget.isProtected) {
      _protectionController.forward(from: 0);
    } else if (oldWidget.isProtected && !widget.isProtected) {
      _protectionController.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _protectionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 66,
    height: 66,
    child: Stack(
      alignment: Alignment.center,
      children: [
        widget.child,
        if (widget.isProtected)
          AnimatedBuilder(
            animation: _protectionController,
            builder:
                (context, _) => Transform.scale(
                  scale: .8 + _protectionController.value * .25,
                  child: Container(
                    width: 61,
                    height: 61,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF79E0C0).withValues(alpha: .85),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF79E0C0).withValues(
                            alpha: .12 + _protectionController.value * .28,
                          ),
                          blurRadius: 13,
                        ),
                      ],
                    ),
                    child: const Align(
                      alignment: Alignment.topRight,
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: Color(0xFF215D54),
                        child: Icon(
                          LucideIcons.shieldCheck,
                          color: Color(0xFFB8F4DE),
                          size: 14,
                        ),
                      ),
                    ),
                  ),
                ),
          ),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final progress = _controller.value;
            final opacity =
                progress < .35 ? progress / .35 : (1 - progress) / .65;
            return IgnorePointer(
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0).toDouble(),
                child: Transform.scale(
                  scale: .35 + progress * .8,
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFD94E61).withValues(alpha: .28),
                      border: Border.all(
                        color: const Color(0xFFFF8394),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      LucideIcons.skull,
                      color: Color(0xFFFFD8DC),
                      size: 29,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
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
