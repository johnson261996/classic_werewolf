import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/game_models.dart';
import '../services/socket_game_client.dart';
import '../theme/app_theme.dart';
import 'game_screen.dart';

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({
    super.key,
    required this.playerName,
    required this.settings,
    this.joinCode,
    this.quickMatch = false,
  });

  final String playerName;
  final RoomSettings settings;
  final String? joinCode;
  final bool quickMatch;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  late RoomSettings _settings = widget.settings;
  bool _requestStarted = false;
  bool _gameOpened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requestStarted) return;
    _requestStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _startRoomRequest());
  }

  Future<void> _startRoomRequest() async {
    if (!mounted) return;
    final client = context.read<SocketGameClient>();
    try {
      if (widget.quickMatch) {
        await client.quickMatch(
          playerName: widget.playerName,
          settings: _settings,
        );
      } else if (widget.joinCode != null) {
        await client.joinRoom(
          playerName: widget.playerName,
          code: widget.joinCode!,
        );
      } else {
        await client.createRoom(
          playerName: widget.playerName,
          settings: _settings,
        );
      }
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  void _maybeOpenGame(SocketGameClient client) {
    if (_gameOpened ||
        client.phase == GamePhase.lobby ||
        client.phase == GamePhase.finished) {
      return;
    }
    _gameOpened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(builder: (_) => const GameScreen.online()),
        );
      }
    });
  }

  void _copyInvite(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Room code copied!')));
  }

  void _fillWithBots(SocketGameClient client) {
    final openSeats = _settings.playerCount - client.players.length;
    if (openSeats <= 0) return;
    client.addBots(openSeats);
  }

  void _openTimerSettings() {
    var pending = _settings;
    showDialog<void>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, update) => AlertDialog(
                  title: const Text('Phase timers'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _timerSlider(
                          'Night',
                          pending.nightSeconds,
                          10,
                          45,
                          (value) => update(
                            () =>
                                pending = pending.copyWith(nightSeconds: value),
                          ),
                        ),
                        _timerSlider(
                          'Morning',
                          pending.morningSeconds,
                          5,
                          15,
                          (value) => update(
                            () =>
                                pending = pending.copyWith(
                                  morningSeconds: value,
                                ),
                          ),
                        ),
                        _timerSlider(
                          'Discussion',
                          pending.discussionSeconds,
                          20,
                          120,
                          (value) => update(
                            () =>
                                pending = pending.copyWith(
                                  discussionSeconds: value,
                                ),
                          ),
                        ),
                        _timerSlider(
                          'Voting',
                          pending.votingSeconds,
                          10,
                          45,
                          (value) => update(
                            () =>
                                pending = pending.copyWith(
                                  votingSeconds: value,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () {
                        setState(() => _settings = pending);
                        context.read<SocketGameClient>().updateSettings(
                          pending,
                        );
                        Navigator.pop(context);
                      },
                      child: const Text('Save'),
                    ),
                  ],
                ),
          ),
    );
  }

  Widget _timerSlider(
    String label,
    int value,
    int min,
    int max,
    ValueChanged<int> onChanged,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(label)),
          Text('$value sec', style: const TextStyle(color: AppTheme.accent)),
        ],
      ),
      Slider(
        value: value.toDouble(),
        min: min.toDouble(),
        max: max.toDouble(),
        divisions: max - min,
        onChanged: (next) => onChanged(next.round()),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Consumer<SocketGameClient>(
    builder: (context, client, _) {
      _maybeOpenGame(client);
      final players = client.players;
      final code = client.roomCode ?? widget.joinCode ?? '······';
      final joined = players.isNotEmpty;
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () {
              context.read<SocketGameClient>().leaveRoom();
              Navigator.pop(context);
            },
            icon: const Icon(LucideIcons.arrowLeft),
          ),
          title: Text(
            widget.quickMatch ? 'Quick match' : 'Private room',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Configure timers',
              onPressed: client.isHost && joined ? _openTimerSettings : null,
              icon: const Icon(LucideIcons.slidersHorizontal),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                      children: [
                        _roomCodeCard(code, client),
                        const SizedBox(height: 17),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'The party',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              '${players.length} / ${_settings.playerCount}',
                              style: const TextStyle(
                                color: AppTheme.accent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 11),
                        _seatGrid(players, _settings.playerCount),
                        const SizedBox(height: 16),
                        _roleSetupCard(_settings),
                        if (client.errorMessage != null) ...[
                          const SizedBox(height: 12),
                          _errorCard(client.errorMessage!),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!joined || players.length < _settings.playerCount)
                          OutlinedButton.icon(
                            onPressed:
                                client.isHost && joined
                                    ? () => _fillWithBots(client)
                                    : null,
                            icon: const Icon(LucideIcons.bot),
                            label: Text(
                              client.isHost
                                  ? 'Fill empty seats with bots'
                                  : 'Waiting for players…',
                            ),
                          ),
                        const SizedBox(height: 7),
                        FilledButton(
                          onPressed:
                              client.isHost && joined ? client.startGame : null,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                          child: Text(
                            client.isHost
                                ? 'Start game'
                                : 'Waiting for the host',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _roomCodeCard(String code, SocketGameClient client) => Container(
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        colors: [Color(0xFF3B3657), Color(0xFF282C43)],
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ROOM CODE',
                style: TextStyle(
                  color: AppTheme.muted,
                  fontSize: 10,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                code,
                style: const TextStyle(
                  fontSize: 29,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 5,
                ),
              ),
              Text(
                client.isConnected
                    ? 'Tap to invite your friends'
                    : 'Connecting to party server…',
                style: const TextStyle(color: AppTheme.muted, fontSize: 11),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          onPressed: client.roomCode == null ? null : () => _copyInvite(code),
          icon: const Icon(LucideIcons.copy),
          tooltip: 'Copy room code',
        ),
      ],
    ),
  );

  Widget _seatGrid(List<GamePlayer> players, int capacity) {
    final allSeats = List<GamePlayer?>.filled(capacity, null);
    for (var index = 0; index < players.length && index < capacity; index++) {
      allSeats[index] = players[index];
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: capacity,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.06,
      ),
      itemBuilder: (context, index) {
        final player = allSeats[index];
        return Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color:
                player == null
                    ? Colors.white.withValues(alpha: .025)
                    : AppTheme.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color:
                  player == null
                      ? Colors.white.withValues(alpha: .07)
                      : Colors.white.withValues(alpha: .1),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor:
                    player == null ? Colors.white10 : const Color(0xFF3D3A54),
                child: Icon(
                  player == null
                      ? LucideIcons.userRound
                      : player.isBot
                      ? LucideIcons.bot
                      : LucideIcons.userRound,
                  size: 18,
                  color: player == null ? AppTheme.muted : AppTheme.accent,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                player?.name ?? 'Open seat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: player == null ? AppTheme.muted : Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (player?.isHost == true)
                const Text(
                  'HOST',
                  style: TextStyle(
                    color: AppTheme.accent,
                    fontSize: 8,
                    letterSpacing: 1,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _roleSetupCard(RoomSettings settings) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.shield, color: AppTheme.accent, size: 17),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'ROLE DECK',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                  letterSpacing: 1.3,
                ),
              ),
            ),
            if (settings.playerCount >= 9)
              Row(
                children: [
                  const Text('Witch', style: TextStyle(fontSize: 11)),
                  Switch.adaptive(
                    value: settings.includeWitch,
                    onChanged: (value) {
                      final next = settings.copyWith(includeWitch: value);
                      setState(() => _settings = next);
                      context.read<SocketGameClient>().updateSettings(next);
                    },
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${settings.playerCount >= 12 ? 3 : 2} Werewolves · Seer · Doctor'
          '${settings.playerCount >= 9 ? ' · Hunter' : ''}'
          '${settings.includeWitch && settings.playerCount >= 9 ? ' · Witch' : ''}'
          ' · Villagers',
          style: const TextStyle(color: AppTheme.muted, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _errorCard(String error) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF4A2937),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(error, style: const TextStyle(color: Color(0xFFFFCFD8))),
  );
}
