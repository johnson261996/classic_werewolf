import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/game_models.dart';
import '../services/socket_game_client.dart';
import '../services/solo_game_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/game_chat_widgets.dart';
import '../widgets/game_overlays.dart';
import '../widgets/game_player_widgets.dart';

class GameScreen extends StatefulWidget {
  const GameScreen.solo({super.key, required this.controller})
    : isOnline = false;
  const GameScreen.online({super.key}) : controller = null, isOnline = true;

  final SoloGameController? controller;
  final bool isOnline;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  String? _selectedOnlineTarget;
  ChatChannel _channel = ChatChannel.public;
  bool _roleRevealed = false;
  bool _roleAcknowledged = false;
  bool _micOn = false;
  bool _rolePeek = false;
  Timer? _roleRevealDismissTimer;

  @override
  void dispose() {
    _roleRevealDismissTimer?.cancel();
    widget.controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isOnline) {
      return AnimatedBuilder(
        animation: context.watch<SocketGameClient>(),
        builder: (context, _) => _buildOnline(context.read<SocketGameClient>()),
      );
    }
    final controller = widget.controller!;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _buildSolo(controller),
    );
  }

  Widget _buildSolo(SoloGameController game) {
    final messages =
        game.messages
            .where(
              (message) =>
                  message.channel ==
                  _activeChannel(game.isAlive, game.canWolfChat),
            )
            .toList();
    return _gameScaffold(
      phase: game.phase,
      seconds: game.secondsLeft,
      round: game.round,
      players: game.players,
      myPlayerId: game.self.id,
      role: game.myRole,
      roomCode: 'SOLO',
      messages: messages,
      selectedTarget: game.selectedTargetId,
      announcement: game.announcement,
      wolfVoteStatus:
          game.myRole == PlayerRole.werewolf && game.phase == GamePhase.night
              ? 'Pack vote · ${game.wolfVotesCast}/${game.wolfVotesNeeded} votes'
              : null,
      protectedTargetId: game.protectedTargetId,
      privateResult: game.seerResult,
      winner: game.winner,
      winningTeam: game.winningTeam,
      mvpId: game.mvpId,
      isAlive: game.isAlive,
      isHost: true,
      canWolfChat: game.canWolfChat,
      canGhostChat: game.canGhostChat,
      seerCanInvestigate: game.seerCanInvestigate,
      witchCanHeal: game.witchCanHeal,
      witchCanPoison: game.witchCanPoison,
      onSelect:
          (gamePlayer) => setState(() => game.setSelectedTarget(gamePlayer.id)),
      onAction: (action, target) {
        if (action == 'skip') {
          game.skipVote();
        } else if (action == 'confirm-vote') {
          game.confirmVote();
        } else if (action == 'heal') {
          game.useWitchHeal();
        } else if (action == 'advance') {
          game.advancePhase();
        } else if (action == 'poison') {
          game.useWitchPoison();
        } else if (action == 'vote') {
          if (target != null) game.setSelectedTarget(target);
          game.confirmVote();
        } else if (action == 'shoot') {
          if (target != null) game.setSelectedTarget(target);
          game.submitNightAction(action: action);
        } else {
          if (target != null) game.setSelectedTarget(target);
          game.submitNightAction(action: action);
        }
      },
      onSendChat: (text, channel) => game.sendChat(text, channel),
      onReaction: (emoji, channel) => game.sendReaction(emoji, channel),
      micOn: game.isMicOn,
      onMic: game.toggleMic,
      roleReveal: game.phase == GamePhase.roleReveal && !_roleAcknowledged,
      roleRevealed: _roleRevealed,
      onRevealRole: () => _onRoleWheelStopped(),
      rolePeek: _rolePeek,
      onToggleRolePeek: () => setState(() => _rolePeek = !_rolePeek),
      onReplay: () {
        Navigator.of(context).popUntil((route) => route.isFirst);
      },
    );
  }

  Widget _buildOnline(SocketGameClient client) {
    final activeChannel = _activeChannel(client.isAlive, client.canWolfChat);
    final messages =
        client.messages
            .where((message) => message.channel == activeChannel)
            .toList();
    final players = client.players;
    return _gameScaffold(
      phase: client.phase,
      seconds: client.secondsLeft,
      round: client.round,
      players: players,
      myPlayerId: client.playerId ?? '',
      role: client.myRole,
      roomCode: client.roomCode ?? 'ROOM',
      messages: messages,
      selectedTarget: _selectedOnlineTarget,
      announcement: client.announcement,
      wolfVoteStatus:
          client.myRole == PlayerRole.werewolf &&
                  (client.phase == GamePhase.night || client.hasRecentWolfVote)
              ? client.phase == GamePhase.night
                  ? 'Pack vote · ${client.wolfVotesCast}/${client.wolfVotesNeeded} votes'
                  : 'Pack vote · final tally'
              : null,
      protectedTargetId: client.protectedTargetId,
      privateResult: client.privateResult,
      winner: client.winner,
      winningTeam: client.winningTeam,
      mvpId: client.mvpId,
      isAlive: client.isAlive,
      isHost: client.isHost,
      canWolfChat: client.canWolfChat,
      canGhostChat: client.canGhostChat,
      seerCanInvestigate: client.seerCanInvestigate,
      witchCanHeal: client.witchHealAvailable,
      witchCanPoison: client.witchPoisonAvailable,
      onSelect: (player) => setState(() => _selectedOnlineTarget = player.id),
      onAction: (action, target) {
        if (action == 'skip') {
          client.sendAction('skip');
        } else {
          client.sendAction(action, targetId: target);
        }
      },
      onSendChat: client.sendChat,
      onReaction: client.sendChat,
      micOn: _micOn,
      onMic: () => setState(() => _micOn = !_micOn),
      roleReveal: client.hasPendingRoleReveal && !_roleAcknowledged,
      roleRevealed: _roleRevealed,
      onRevealRole:
          () =>
              _onRoleWheelStopped(onAcknowledge: client.acknowledgeRoleReveal),
      rolePeek: _rolePeek,
      onToggleRolePeek: () => setState(() => _rolePeek = !_rolePeek),
      onReplay: () => Navigator.of(context).popUntil((route) => route.isFirst),
    );
  }

  ChatChannel _activeChannel(bool alive, bool wolfChat) {
    if (!alive) return ChatChannel.ghosts;
    if (_channel == ChatChannel.wolves && wolfChat) return ChatChannel.wolves;
    return ChatChannel.public;
  }

  void _onRoleWheelStopped({VoidCallback? onAcknowledge}) {
    if (_roleRevealed || !mounted) return;
    setState(() => _roleRevealed = true);
    _roleRevealDismissTimer?.cancel();
    _roleRevealDismissTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _roleAcknowledged = true);
      onAcknowledge?.call();
    });
  }

  Widget _gameScaffold({
    required GamePhase phase,
    required int seconds,
    required int round,
    required List<GamePlayer> players,
    required String myPlayerId,
    required PlayerRole? role,
    required String roomCode,
    required List<GameChatMessage> messages,
    required String? selectedTarget,
    required String? announcement,
    required String? wolfVoteStatus,
    required String? protectedTargetId,
    required String? privateResult,
    required String? winner,
    required String? winningTeam,
    required String? mvpId,
    required bool isAlive,
    required bool isHost,
    required bool canWolfChat,
    required bool canGhostChat,
    required bool seerCanInvestigate,
    required bool witchCanHeal,
    required bool witchCanPoison,
    required ValueChanged<GamePlayer> onSelect,
    required void Function(String, String?) onAction,
    required void Function(String, ChatChannel) onSendChat,
    required void Function(String, ChatChannel) onReaction,
    required bool micOn,
    required VoidCallback onMic,
    required bool roleReveal,
    required bool roleRevealed,
    required VoidCallback onRevealRole,
    required bool rolePeek,
    required VoidCallback onToggleRolePeek,
    required VoidCallback onReplay,
  }) {
    final night = phase.isNight;
    final aliveCount = players.where((player) => player.alive).length;
    final canChoose =
        phase == GamePhase.night ||
        phase == GamePhase.voting ||
        phase == GamePhase.hunter;
    final panelColor =
        night ? const Color(0xFF171B34) : const Color(0xFF2C2926);

    return Scaffold(
      backgroundColor: panelColor,
      appBar: AppBar(
        backgroundColor: panelColor,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Leave game',
          onPressed: () {
            if (widget.isOnline) {
              context.read<SocketGameClient>().leaveRoom();
              Navigator.of(context).popUntil((route) => route.isFirst);
            } else {
              Navigator.maybePop(context);
            }
          },
          icon: const Icon(LucideIcons.arrowLeft),
        ),
        title: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            Clipboard.setData(ClipboardData(text: roomCode));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Room code copied')));
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.users, size: 16),
              const SizedBox(width: 6),
              Text(
                roomCode,
                style: const TextStyle(
                  fontSize: 13,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(LucideIcons.copy, size: 13),
            ],
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 15),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              '$aliveCount/${players.length} ALIVE',
              style: const TextStyle(
                fontSize: 9,
                letterSpacing: .5,
                color: AppTheme.accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 900),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors:
                    night
                        ? const [Color(0xFF171B34), Color(0xFF10131F)]
                        : const [Color(0xFF3B3028), Color(0xFF171A22)],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  _phaseBar(phase, round, seconds, aliveCount, announcement),
                  if (privateResult != null) _privateResultCard(privateResult),
                  Expanded(
                    child: Column(
                      children: [
                        _centerStatus(phase, round, seconds),
                        if (wolfVoteStatus != null)
                          Container(
                            margin: const EdgeInsets.fromLTRB(14, 2, 14, 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF763E53,
                              ).withValues(alpha: .5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  LucideIcons.vote,
                                  color: Color(0xFFFFB4BD),
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  wolfVoteStatus,
                                  style: const TextStyle(
                                    color: Color(0xFFFFD8DC),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Expanded(
                          child: GridView.builder(
                            padding: const EdgeInsets.fromLTRB(13, 6, 13, 9),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                  childAspectRatio: 1.04,
                                ),
                            itemCount: players.length,
                            itemBuilder: (context, index) {
                              final player = players[index];
                              final selectable =
                                  canChoose &&
                                  player.alive &&
                                  (role != PlayerRole.seer ||
                                      seerCanInvestigate) &&
                                  (player.id != myPlayerId ||
                                      (phase == GamePhase.night &&
                                          role == PlayerRole.doctor)) &&
                                  (role != PlayerRole.doctor ||
                                      player.id !=
                                          widget
                                              .controller
                                              ?.lastDoctorTargetId);
                              return PlayerSeat(
                                player: player,
                                seat: index + 1,
                                isSelf: player.id == myPlayerId,
                                selected: player.id == selectedTarget,
                                selectable: selectable,
                                isPackVote:
                                    role == PlayerRole.werewolf &&
                                    (phase == GamePhase.night ||
                                        (widget.isOnline &&
                                            context
                                                .read<SocketGameClient>()
                                                .hasRecentWolfVote)),
                                isProtected: player.id == protectedTargetId,
                                showRole:
                                    phase == GamePhase.finished ||
                                    !player.alive,
                                isMvp: player.id == mvpId,
                                onTap: () => onSelect(player),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  _actionDrawer(
                    phase: phase,
                    role: role,
                    isAlive: isAlive,
                    isHost: isHost,
                    seerCanInvestigate: seerCanInvestigate,
                    selectedTarget: selectedTarget,
                    witchCanHeal: witchCanHeal,
                    witchCanPoison: witchCanPoison,
                    rolePeek: rolePeek,
                    onToggleRolePeek: onToggleRolePeek,
                    onAction: onAction,
                  ),
                  GameChatPanel(
                    messages: messages,
                    channel: _activeChannel(isAlive, canWolfChat),
                    showWolfTab: canWolfChat,
                    showGhostTab: canGhostChat,
                    isAlive: isAlive,
                    micOn: micOn,
                    onMic: onMic,
                    onChannel: (channel) => setState(() => _channel = channel),
                    onSend: onSendChat,
                    onReaction: onReaction,
                  ),
                ],
              ),
            ),
          ),
          if (roleReveal && role != null)
            RoleRevealOverlay(
              role: role,
              revealed: roleRevealed,
              onReveal: onRevealRole,
            ),
          if (phase == GamePhase.finished)
            GameOverOverlay(
              team: winningTeam,
              winner: winner,
              players: players,
              mvpId: mvpId,
              onReplay: onReplay,
            ),
        ],
      ),
    );
  }

  Widget _phaseBar(
    GamePhase phase,
    int round,
    int seconds,
    int aliveCount,
    String? announcement,
  ) {
    final night = phase.isNight;
    final phaseText = switch (phase) {
      GamePhase.night => 'Night $round',
      GamePhase.morning => 'Morning',
      GamePhase.discussion => 'Day $round · Discussion',
      GamePhase.voting => 'Day $round · Voting',
      GamePhase.hunter => 'Hunter’s final shot',
      GamePhase.roleReveal => 'Role reveal',
      GamePhase.finished => 'Game complete',
      GamePhase.lobby => 'Waiting for players',
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 800),
      margin: const EdgeInsets.fromLTRB(13, 3, 13, 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color:
            night
                ? const Color(0xFF282747)
                : const Color(0xFF544139).withValues(alpha: .9),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: (night ? AppTheme.nightIndigo : AppTheme.accent).withValues(
            alpha: .25,
          ),
        ),
      ),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            transitionBuilder:
                (child, animation) => RotationTransition(
                  turns: animation,
                  child: FadeTransition(opacity: animation, child: child),
                ),
            child: Icon(
              night ? LucideIcons.moon : LucideIcons.sun,
              key: ValueKey(night),
              color: night ? AppTheme.nightIndigo : AppTheme.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  phaseText,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (announcement != null)
                  Text(
                    announcement,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppTheme.muted, fontSize: 10),
                  ),
              ],
            ),
          ),
          if (seconds > 0) ...[
            const Icon(LucideIcons.timer, size: 14, color: AppTheme.muted),
            const SizedBox(width: 4),
            Text(
              _formatTime(seconds),
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 9),
          ],
          Text(
            '$aliveCount',
            style: const TextStyle(
              color: AppTheme.accent,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 3),
          const Icon(LucideIcons.heart, size: 13, color: Color(0xFFFF8394)),
        ],
      ),
    );
  }

  Widget _centerStatus(GamePhase phase, int round, int seconds) {
    final title = switch (phase) {
      GamePhase.night => 'Everyone close your eyes',
      GamePhase.morning => 'The sun is rising',
      GamePhase.discussion => 'Talk it out',
      GamePhase.voting => 'Cast your vote',
      GamePhase.hunter => 'Aim carefully',
      GamePhase.roleReveal => 'Your secret role',
      GamePhase.finished => 'The village remembers',
      GamePhase.lobby => 'Gathering the village',
    };
    final subtitle = switch (phase) {
      GamePhase.night => 'Special roles, make your move',
      GamePhase.morning => 'See what happened overnight',
      GamePhase.discussion => 'Who is acting suspicious?',
      GamePhase.voting => 'Tap a player to vote',
      GamePhase.hunter => 'Choose someone to take with you',
      _ => 'Round $round',
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 700),
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: .92, end: 1),
            duration: const Duration(milliseconds: 1400),
            curve: Curves.easeInOut,
            builder:
                (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
            child: Icon(
              phase.isNight ? LucideIcons.moonStar : LucideIcons.sunMedium,
              color: phase.isNight ? AppTheme.nightIndigo : AppTheme.accent,
              size: 26,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppTheme.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          if (phase == GamePhase.voting || phase == GamePhase.discussion)
            Text(
              '${seconds}s',
              style: const TextStyle(color: AppTheme.muted, fontSize: 10),
            ),
        ],
      ),
    );
  }

  Widget _privateResultCard(String result) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(13, 0, 13, 7),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFF3C3455),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppTheme.nightIndigo.withValues(alpha: .35)),
    ),
    child: Row(
      children: [
        const Icon(LucideIcons.eye, color: AppTheme.nightIndigo, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(result, style: const TextStyle(fontSize: 11))),
      ],
    ),
  );

  Widget _actionDrawer({
    required GamePhase phase,
    required PlayerRole? role,
    required bool isAlive,
    required bool isHost,
    required bool seerCanInvestigate,
    required String? selectedTarget,
    required bool witchCanHeal,
    required bool witchCanPoison,
    required bool rolePeek,
    required VoidCallback onToggleRolePeek,
    required void Function(String, String?) onAction,
  }) {
    final targetLabel =
        selectedTarget == null
            ? 'Tap a seat to choose a target'
            : 'Target selected';
    final isNight = phase == GamePhase.night;
    final canTakeHunterShot =
        phase == GamePhase.hunter && role == PlayerRole.hunter;
    final canAct = isAlive || canTakeHunterShot;
    final action =
        phase == GamePhase.voting
            ? 'vote'
            : phase == GamePhase.hunter
            ? 'shoot'
            : switch (role) {
              PlayerRole.werewolf => 'kill',
              PlayerRole.seer => 'investigate',
              PlayerRole.doctor => 'protect',
              PlayerRole.witch => 'poison',
              _ => '',
            };
    final needsTarget =
        (isNight &&
            (role == PlayerRole.werewolf ||
                role == PlayerRole.seer ||
                role == PlayerRole.doctor)) ||
        phase == GamePhase.voting ||
        phase == GamePhase.hunter ||
        (isNight && role == PlayerRole.witch);
    final showAction =
        canAct &&
        (role != PlayerRole.seer || seerCanInvestigate) &&
        ((isNight && needsTarget && role != PlayerRole.witch) ||
            phase == GamePhase.voting ||
            phase == GamePhase.hunter);
    final explanation =
        !canAct
            ? 'You are spectating. Keep the mystery alive in ghost chat.'
            : switch (phase) {
              GamePhase.night when role == PlayerRole.werewolf =>
                'Choose a villager for your pack.',
              GamePhase.night when role == PlayerRole.seer =>
                seerCanInvestigate
                    ? 'Inspect one player to learn their team.'
                    : 'You have checked once. Wait for sunrise.',
              GamePhase.night when role == PlayerRole.doctor =>
                'Protect one player from the wolves.',
              GamePhase.night when role == PlayerRole.witch =>
                'You have one heal and one poison potion.',
              GamePhase.night => 'The village is sleeping. Wait for sunrise.',
              GamePhase.discussion => 'Share a theory, or listen for a slip.',
              GamePhase.voting => 'Choose the player you want to eliminate.',
              GamePhase.hunter => 'You have one final shot.',
              _ => 'Your role is secret. Tap your card to peek.',
            };

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 7),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: .97),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .2),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: role == null ? null : onToggleRolePeek,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    transitionBuilder: (child, animation) {
                      final rotate = Tween<double>(
                        begin: math.pi / 2,
                        end: 0,
                      ).animate(animation);
                      return AnimatedBuilder(
                        animation: rotate,
                        child: child,
                        builder:
                            (context, child) => Transform(
                              alignment: Alignment.center,
                              transform:
                                  Matrix4.identity()
                                    ..setEntry(3, 2, .001)
                                    ..rotateY(rotate.value),
                              child: child,
                            ),
                      );
                    },
                    child: Row(
                      key: ValueKey('$role-$rolePeek'),
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: AppTheme.nightIndigo.withValues(
                            alpha: .15,
                          ),
                          child: Icon(
                            role == PlayerRole.werewolf
                                ? LucideIcons.pawPrint
                                : LucideIcons.shield,
                            size: 16,
                            color: AppTheme.accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rolePeek && role != null
                                    ? role.label
                                    : 'Your secret role',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                rolePeek && role != null
                                    ? role.description
                                    : explanation,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 9,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          LucideIcons.chevronDown,
                          color: AppTheme.muted,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!isAlive)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Text(
                    'GHOST',
                    style: TextStyle(
                      color: AppTheme.nightIndigo,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          if (isNight && role == PlayerRole.witch)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          witchCanHeal ? () => onAction('heal', null) : null,
                      icon: const Icon(LucideIcons.heartPulse, size: 15),
                      label: const Text('Heal tonight'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          selectedTarget == null || !witchCanPoison
                              ? null
                              : () => onAction('poison', selectedTarget),
                      icon: const Icon(LucideIcons.flaskConical, size: 15),
                      label: const Text('Poison target'),
                    ),
                  ),
                ],
              ),
            ),
          if (showAction && (needsTarget || phase == GamePhase.voting))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  if (phase == GamePhase.voting)
                    TextButton(
                      onPressed: () => onAction('skip', null),
                      child: const Text('Skip'),
                    ),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          selectedTarget == null && phase != GamePhase.voting
                              ? null
                              : () => onAction(action, selectedTarget),
                      icon: Icon(
                        phase == GamePhase.voting
                            ? LucideIcons.vote
                            : phase == GamePhase.hunter
                            ? LucideIcons.crosshair
                            : LucideIcons.check,
                        size: 17,
                      ),
                      label: Text(
                        phase == GamePhase.voting
                            ? 'Confirm vote'
                            : phase == GamePhase.hunter
                            ? 'Take the shot'
                            : action == 'kill'
                            ? 'Vote to kill'
                            : action == 'investigate'
                            ? 'Investigate'
                            : action == 'protect'
                            ? 'Protect'
                            : 'Use poison',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (isAlive &&
              (phase == GamePhase.morning ||
                  phase == GamePhase.discussion ||
                  phase == GamePhase.roleReveal))
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Row(
                children: [
                  Icon(
                    phase == GamePhase.discussion
                        ? LucideIcons.messageCircle
                        : LucideIcons.sparkles,
                    size: 15,
                    color: AppTheme.accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      explanation,
                      style: const TextStyle(
                        color: AppTheme.muted,
                        fontSize: 10,
                      ),
                    ),
                  ),
                  if (!widget.isOnline &&
                      isHost &&
                      phase != GamePhase.roleReveal)
                    TextButton(
                      onPressed: () => onAction('advance', null),
                      child: Text(
                        phase == GamePhase.discussion
                            ? 'Start vote'
                            : 'Continue',
                      ),
                    ),
                ],
              ),
            ),
          if (isNight && role == PlayerRole.witch && selectedTarget != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  targetLabel,
                  style: const TextStyle(color: AppTheme.muted, fontSize: 9),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return minutes > 0
        ? '$minutes:${remainder.toString().padLeft(2, '0')}'
        : '0:${remainder.toString().padLeft(2, '0')}';
  }
}
