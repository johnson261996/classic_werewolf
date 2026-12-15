import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

import '../models/game_models.dart';

class SocketGameClient extends ChangeNotifier {
  SocketGameClient({String? serverUrl})
    : serverUrl =
          serverUrl ??
          const String.fromEnvironment(
            'GAME_SERVER_URL',
            defaultValue: 'http://localhost:3000',
          );

  final String serverUrl;
  IO.Socket? _socket;
  Completer<void>? _connecting;
  Timer? _countdownTimer;
  Timer? _wolfVoteRevealTimer;
  Timer? _protectionRevealTimer;
  int? _phaseDeadline;

  bool isConnected = false;
  bool isConnecting = false;
  bool isBusy = false;
  bool isHost = false;
  bool _leavingRoom = false;
  String? errorMessage;
  String? roomCode;
  String? playerId;
  String? rejoinToken;
  String? nickname;
  PlayerRole? myRole;
  bool witchHealAvailable = false;
  bool witchPoisonAvailable = false;
  bool _seerUsedTonight = false;
  bool _seerActionPending = false;
  String? protectedTargetId;
  final Map<String, int> wolfVoteCounts = {};
  int wolfVotesCast = 0;
  int wolfVotesNeeded = 0;
  String? privateResult;
  Map<String, dynamic> room = {};
  GamePhase phase = GamePhase.lobby;
  int secondsLeft = 0;
  int round = 1;
  String? announcement;
  String? winningTeam;
  String? winner;
  String? mvpId;
  final List<GameChatMessage> messages = [];

  List<GamePlayer> get players {
    final raw = room['players'];
    if (raw is! List) return const [];
    final parsed = raw
        .whereType<Map>()
        .map((item) => GamePlayer.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
    if (myRole != PlayerRole.werewolf ||
        !(phase == GamePhase.night || hasRecentWolfVote)) {
      return parsed;
    }
    return parsed
        .map(
          (player) =>
              player.copyWith(voteCount: wolfVoteCounts[player.id] ?? 0),
        )
        .toList(growable: false);
  }

  int get aliveCount => players.where((player) => player.alive).length;
  bool get isAlive {
    final self = players.where((player) => player.id == playerId);
    return self.isEmpty ? true : self.first.alive;
  }

  bool get canWolfChat =>
      myRole == PlayerRole.werewolf && phase == GamePhase.night;
  bool get seerCanInvestigate =>
      myRole == PlayerRole.seer &&
      phase == GamePhase.night &&
      !_seerUsedTonight &&
      !_seerActionPending;
  bool get canGhostChat => !isAlive;
  bool get hasRecentWolfVote =>
      _wolfVoteRevealTimer?.isActive == true && wolfVoteCounts.isNotEmpty;
  bool hasPendingRoleReveal = false;

  Future<void> connect() async {
    if (isConnected) return;
    if (_connecting != null) return _connecting!.future;
    final completer = Completer<void>();
    _connecting = completer;
    isConnecting = true;
    errorMessage = null;
    final socket = IO.io(serverUrl, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
      'reconnection': true,
      'timeout': 8000,
    });
    _socket = socket;
    socket.onConnect((_) {
      isConnected = true;
      isConnecting = false;
      errorMessage = null;
      if (!completer.isCompleted) completer.complete();
      if (roomCode != null && rejoinToken != null) {
        socket.emitWithAck('room:rejoin', {
          'roomCode': roomCode,
          'rejoinToken': rejoinToken,
        }, ack: _acceptRoomAck);
      }
      notifyListeners();
    });
    socket.onConnectError((error) {
      isConnected = false;
      isConnecting = false;
      errorMessage = 'Could not reach the game server: $error';
      if (!completer.isCompleted) completer.completeError(error);
      notifyListeners();
    });
    socket.onDisconnect((_) {
      isConnected = false;
      isConnecting = false;
      notifyListeners();
    });
    socket.on('game:error', _onGameError);
    socket.on('room:snapshot', _onRoomSnapshot);
    socket.on('lobby:updated', _onRoomSnapshot);
    socket.on('game:role', _onPrivateRole);
    socket.on('game:phase', _onPhase);
    socket.on('game:actionResult', _onActionResult);
    socket.on('game:announce', _onAnnouncement);
    socket.on('chat:message', _onChatMessage);
    socket.on('game:ended', _onGameEnded);
    socket.connect();
    try {
      await completer.future.timeout(const Duration(seconds: 9));
    } on TimeoutException {
      isConnecting = false;
      errorMessage = 'The server connection timed out.';
      notifyListeners();
      rethrow;
    } finally {
      if (identical(_connecting, completer)) _connecting = null;
    }
  }

  Future<void> createRoom({
    required String playerName,
    required RoomSettings settings,
  }) async {
    await connect();
    nickname = playerName;
    isBusy = true;
    _emitRoomRequest('room:create', {
      'name': playerName,
      ..._settingsPayload(settings),
    });
    notifyListeners();
  }

  Future<void> joinRoom({
    required String playerName,
    required String code,
  }) async {
    await connect();
    nickname = playerName;
    isBusy = true;
    _emitRoomRequest('room:join', {
      'roomCode': code.trim().toUpperCase(),
      'name': playerName,
    });
    notifyListeners();
  }

  Future<void> quickMatch({
    required String playerName,
    required RoomSettings settings,
  }) async {
    await connect();
    nickname = playerName;
    isBusy = true;
    _emitRoomRequest('room:quickMatch', {
      'name': playerName,
      ..._settingsPayload(settings),
    });
    notifyListeners();
  }

  void updateSettings(RoomSettings settings) {
    _emitRoom('lobby:settings', {'settings': _settingsPayload(settings)});
  }

  void addBots(int count) {
    _emitRoom('lobby:addBots', {'count': count});
  }

  void startGame() {
    _emitRoom('game:start', const {});
  }

  void leaveRoom() {
    _countdownTimer?.cancel();
    _wolfVoteRevealTimer?.cancel();
    _protectionRevealTimer?.cancel();
    _countdownTimer = null;
    _phaseDeadline = null;
    if (isConnected && roomCode != null) {
      _leavingRoom = true;
      _socket?.emitWithAck('room:leave', {
        'roomCode': roomCode,
      }, ack: (_) => _leavingRoom = false);
    }
    roomCode = null;
    playerId = null;
    rejoinToken = null;
    myRole = null;
    witchHealAvailable = false;
    witchPoisonAvailable = false;
    _seerUsedTonight = false;
    _seerActionPending = false;
    protectedTargetId = null;
    protectedTargetId = null;
    wolfVoteCounts.clear();
    wolfVotesCast = 0;
    wolfVotesNeeded = 0;
    hasPendingRoleReveal = false;
    privateResult = null;
    room = {};
    phase = GamePhase.lobby;
    round = 1;
    secondsLeft = 0;
    announcement = null;
    winner = null;
    winningTeam = null;
    mvpId = null;
    messages.clear();
    isHost = false;
    isBusy = false;
    errorMessage = null;
    notifyListeners();
  }

  void sendAction(String action, {String? targetId}) {
    if (action == 'investigate' &&
        seerCanInvestigate &&
        isConnected &&
        roomCode != null) {
      _seerActionPending = true;
      notifyListeners();
    }
    final payload = switch (action) {
      'skip' => <String, Object?>{'skip': true},
      'heal' => <String, Object?>{'heal': true},
      'poison' => <String, Object?>{
        if (targetId != null) 'poisonTargetId': targetId,
      },
      _ => <String, Object?>{if (targetId != null) 'targetId': targetId},
    };
    _emitRoom('game:action', payload);
  }

  void sendChat(String text, ChatChannel channel) {
    final clean = text.trim();
    if (clean.isEmpty || clean.length > 500) return;
    _emitRoom('chat:send', {
      'channel': switch (channel) {
        ChatChannel.public => 'public',
        ChatChannel.wolves => 'wolves',
        ChatChannel.ghosts => 'ghosts',
      },
      'message': clean,
    });
  }

  void acknowledgeRoleReveal() {
    hasPendingRoleReveal = false;
    notifyListeners();
  }

  void _emitRoom(String event, Map<String, Object?> payload) {
    if (!isConnected || roomCode == null) {
      errorMessage = 'Join a room before sending game actions.';
      notifyListeners();
      return;
    }
    _socket!.emit(event, {'roomCode': roomCode, ...payload});
  }

  void _emitRoomRequest(String event, Map<String, Object?> payload) {
    _socket!.emitWithAck(event, payload, ack: _acceptRoomAck);
  }

  Map<String, Object?> _settingsPayload(RoomSettings settings) => {
    'capacity': settings.playerCount,
    'witchEnabled': settings.includeWitch,
    'timers': {
      'roleReveal': settings.roleRevealSeconds,
      'night': settings.nightSeconds,
      'morning': settings.morningSeconds,
      'discussion': settings.discussionSeconds,
      'voting': settings.votingSeconds,
    },
  };

  void _acceptRoomAck(dynamic data) {
    final response = _toMap(data);
    if (response['ok'] != true) {
      errorMessage =
          response['error']?.toString() ?? 'The room request failed.';
      isBusy = false;
      notifyListeners();
      return;
    }
    roomCode = response['roomCode']?.toString() ?? roomCode;
    playerId = response['playerId']?.toString() ?? playerId;
    rejoinToken = response['rejoinToken']?.toString() ?? rejoinToken;
    final snapshot = response['snapshot'];
    if (snapshot is Map) _onRoomSnapshot(snapshot);
    isHost = room['hostId']?.toString() == playerId;
    isBusy = false;
    errorMessage = null;
    notifyListeners();
  }

  void _onGameError(dynamic data) {
    final map = _toMap(data);
    _seerActionPending = false;
    errorMessage = map['message']?.toString() ?? 'The game request failed.';
    isBusy = false;
    notifyListeners();
  }

  void _onRoomSnapshot(dynamic data) {
    if (_leavingRoom) return;
    final map = _toMap(data);
    final rawRoom = map['room'] is Map ? map['room'] : map;
    final nextPhase = _parsePhase(
      rawRoom is Map ? rawRoom['phase'] : map['phase'],
    );
    if (nextPhase != null && nextPhase != phase) _handlePhaseChange(nextPhase);
    room = Map<String, dynamic>.from(rawRoom as Map);
    roomCode =
        room['roomCode']?.toString() ??
        room['code']?.toString() ??
        map['roomCode']?.toString() ??
        roomCode;
    playerId = map['playerId']?.toString() ?? playerId;
    isHost =
        room['hostId']?.toString() == playerId ||
        map['isHost'] == true ||
        room['isHost'] == true;
    phase = nextPhase ?? phase;
    _syncCountdown(room['deadline'] ?? map['deadline']);
    round = _number(room['round'] ?? map['round'], round);
    isBusy = false;
    errorMessage = null;
    notifyListeners();
  }

  void _onPrivateRole(dynamic data) {
    final map = _toMap(data);
    myRole = _parseRole(map['role']);
    witchHealAvailable = map['witchHealAvailable'] == true;
    witchPoisonAvailable = map['witchPoisonAvailable'] == true;
    _seerUsedTonight = false;
    _seerActionPending = false;
    protectedTargetId = null;
    hasPendingRoleReveal = true;
    privateResult = map['result']?.toString();
    notifyListeners();
  }

  void _onPhase(dynamic data) {
    final map = _toMap(data);
    final nextPhase = _parsePhase(map['phase']) ?? phase;
    if (nextPhase != phase) _handlePhaseChange(nextPhase);
    phase = nextPhase;
    _syncCountdown(map['deadline']);
    round = _number(map['round'], round);
    announcement = map['announcement']?.toString() ?? announcement;
    notifyListeners();
  }

  void _handlePhaseChange(GamePhase nextPhase) {
    if (phase == GamePhase.night &&
        myRole == PlayerRole.werewolf &&
        wolfVoteCounts.isNotEmpty &&
        nextPhase != GamePhase.night) {
      _wolfVoteRevealTimer?.cancel();
      _wolfVoteRevealTimer = Timer(const Duration(seconds: 3), () {
        wolfVoteCounts.clear();
        wolfVotesCast = 0;
        wolfVotesNeeded = 0;
        notifyListeners();
      });
    } else if (nextPhase == GamePhase.night || phase != GamePhase.night) {
      _wolfVoteRevealTimer?.cancel();
      _wolfVoteRevealTimer = null;
      wolfVoteCounts.clear();
      wolfVotesCast = 0;
      wolfVotesNeeded = 0;
    }
    if (nextPhase == GamePhase.night) {
      _seerUsedTonight = false;
      _seerActionPending = false;
      _protectionRevealTimer?.cancel();
      _protectionRevealTimer = null;
      protectedTargetId = null;
    } else if (phase == GamePhase.night && protectedTargetId != null) {
      _protectionRevealTimer?.cancel();
      _protectionRevealTimer = Timer(const Duration(seconds: 3), () {
        protectedTargetId = null;
        notifyListeners();
      });
    } else {
      protectedTargetId = null;
    }
  }

  void _onActionResult(dynamic data) {
    final map = _toMap(data);
    if (map['kind'] == 'wolfVotes') {
      wolfVoteCounts
        ..clear()
        ..addEntries(
          (map['targets'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (target) => MapEntry(
                  target['targetId']?.toString() ?? '',
                  _number(target['count'], 0),
                ),
              )
              .where((entry) => entry.key.isNotEmpty),
        );
      wolfVotesCast = _number(map['votesCast'], 0);
      wolfVotesNeeded = _number(map['votesNeeded'], 0);
      notifyListeners();
      return;
    }
    if (map['kind'] == 'doctorProtection') {
      _protectionRevealTimer?.cancel();
      _protectionRevealTimer = null;
      protectedTargetId = map['targetId']?.toString();
      privateResult = '${map['name'] ?? 'Your target'} is protected tonight.';
      notifyListeners();
      return;
    }
    if (map['witchHealAvailable'] is bool) {
      witchHealAvailable = map['witchHealAvailable'] as bool;
    }
    if (map['witchPoisonAvailable'] is bool) {
      witchPoisonAvailable = map['witchPoisonAvailable'] as bool;
    }
    if (map['kind'] == 'accepted') {
      notifyListeners();
      return;
    }
    if (map['kind'] == 'investigation') {
      _seerUsedTonight = true;
      _seerActionPending = false;
      final faction = map['faction'] == 'wolf' ? 'Werewolf' : 'Good';
      privateResult = '${map['name'] ?? 'That player'} is $faction.';
    } else {
      privateResult = map['message']?.toString() ?? map['result']?.toString();
    }
    notifyListeners();
  }

  void _onAnnouncement(dynamic data) {
    final map = _toMap(data);
    if (map['tied'] == true) {
      announcement = 'The vote is tied. Nobody is eliminated.';
    } else if (map['eliminated'] is List) {
      final names =
          (map['eliminated'] as List)
              .map((item) {
                if (item is Map) return item['name']?.toString();
                final id = item?.toString();
                final matchingPlayer = players.where(
                  (player) => player.id == id,
                );
                return matchingPlayer.isEmpty
                    ? null
                    : matchingPlayer.first.name;
              })
              .whereType<String>()
              .toList();
      announcement =
          names.isEmpty
              ? (map.containsKey('round')
                  ? 'Peaceful night — no one was eliminated.'
                  : 'No one was eliminated.')
              : map.containsKey('round')
              ? '${names.join(', ')} eliminated overnight.'
              : '${names.join(', ')} was eliminated.';
    } else if (map['name'] != null) {
      announcement = '${map['name']} was eliminated.';
    } else {
      announcement = map['message']?.toString() ?? data?.toString();
    }
    notifyListeners();
  }

  void _onChatMessage(dynamic data) {
    final map = _toMap(data);
    messages.add(GameChatMessage.fromJson(map));
    notifyListeners();
  }

  void _onGameEnded(dynamic data) {
    final map = _toMap(data);
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _phaseDeadline = null;
    secondsLeft = 0;
    phase = GamePhase.finished;
    winningTeam =
        map['winningTeam']?.toString() ??
        (map['winner'] == 'wolves' ? 'Werewolves' : 'Villagers');
    winner = map['message']?.toString();
    final mvp = map['mvp'];
    mvpId =
        map['mvpId']?.toString() ??
        (mvp is Map ? mvp['playerId']?.toString() : null);
    room = {
      ...room,
      'players': map['players'] ?? room['players'],
      'phase': 'finished',
    };
    notifyListeners();
  }

  Map<String, dynamic> _toMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  int _number(dynamic value, int fallback) =>
      value is num ? value.toInt() : fallback;

  GamePhase? _parsePhase(dynamic value) {
    if (value is! String) return null;
    if (value == 'ended') return GamePhase.finished;
    for (final item in GamePhase.values) {
      if (item.name.toLowerCase() == value.toLowerCase()) return item;
    }
    return null;
  }

  PlayerRole? _parseRole(dynamic value) {
    if (value is! String) return null;
    if (value == 'wolf') return PlayerRole.werewolf;
    for (final item in PlayerRole.values) {
      if (item.name == value.toLowerCase()) return item;
    }
    return null;
  }

  int _secondsUntil(dynamic deadline, int fallback) {
    if (deadline is! num) return fallback;
    return ((deadline.toInt() - DateTime.now().millisecondsSinceEpoch) / 1000)
        .ceil()
        .clamp(0, 3600)
        .toInt();
  }

  void _syncCountdown(dynamic deadline) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (deadline is! num) {
      _phaseDeadline = null;
      secondsLeft = 0;
      return;
    }
    _phaseDeadline = deadline.toInt();
    secondsLeft = _secondsUntil(_phaseDeadline, 0);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = _secondsUntil(_phaseDeadline, 0);
      if (next != secondsLeft) {
        secondsLeft = next;
        notifyListeners();
      }
      if (next == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _wolfVoteRevealTimer?.cancel();
    _protectionRevealTimer?.cancel();
    _socket?.dispose();
    super.dispose();
  }
}
