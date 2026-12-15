import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/game_models.dart';

class SoloGameController extends ChangeNotifier {
  SoloGameController({
    required String playerName,
    RoomSettings settings = const RoomSettings(),
    this.quickDemo = true,
  }) : settings = settings {
    _createPlayers(playerName);
    _enterPhase(GamePhase.roleReveal, _roleRevealSeconds, _beginNight);
  }

  final RoomSettings settings;
  final bool quickDemo;
  final Random _random = Random();
  final List<GameChatMessage> _messages = [];
  final Map<String, int> _suspicion = {};
  final Map<String, String> _wolfVotes = {};

  late List<GamePlayer> _players;
  Timer? _phaseTimer;
  Timer? _protectionRevealTimer;
  GamePhase phase = GamePhase.lobby;
  int secondsLeft = 0;
  int round = 1;
  String? selectedTargetId;
  String? nightAction;
  String? seerResult;
  String? announcement;
  String? winner;
  String? winningTeam;
  String? mvpId;
  String? _wolfTargetId;
  String? _doctorTargetId;
  String? _lastDoctorTarget;
  String? protectedTargetId;
  String? _pendingHunterId;
  bool _witchHealUsed = false;
  bool _witchHealedTonight = false;
  bool _witchPoisonUsed = false;
  bool _seerUsedTonight = false;
  bool _humanSkipped = false;
  bool isMicOn = false;

  static const _botNames = [
    'Mochi',
    'Rin',
    'Boba',
    'Mika',
    'Sunny',
    'Kiki',
    'Pip',
    'Clover',
    'Nori',
    'Yuki',
    'Miso',
  ];

  List<GamePlayer> get players {
    if (!isWerewolf || phase != GamePhase.night) {
      return List.unmodifiable(_players);
    }
    final counts = <String, int>{};
    for (final targetId in _wolfVotes.values) {
      counts.update(targetId, (count) => count + 1, ifAbsent: () => 1);
    }
    return List.unmodifiable(
      _players.map(
        (player) => player.copyWith(voteCount: counts[player.id] ?? 0),
      ),
    );
  }

  List<GamePlayer> get alivePlayers =>
      _players.where((player) => player.alive).toList(growable: false);
  List<GameChatMessage> get messages => List.unmodifiable(_messages);
  GamePlayer get self => _players.firstWhere((player) => player.id == 'human');
  PlayerRole get myRole => self.role!;
  bool get isAlive => self.alive;
  bool get isWerewolf => myRole == PlayerRole.werewolf;
  bool get canWolfChat => isWerewolf && phase == GamePhase.night;
  bool get canGhostChat => !isAlive;
  bool get seerCanInvestigate =>
      myRole == PlayerRole.seer &&
      phase == GamePhase.night &&
      !_seerUsedTonight;
  String? get lastDoctorTargetId => _lastDoctorTarget;
  int get wolfVotesCast => _wolfVotes.length;
  int get wolfVotesNeeded =>
      _players
          .where((player) => player.alive && player.role == PlayerRole.werewolf)
          .length;
  bool get witchCanHeal =>
      myRole == PlayerRole.witch && !_witchHealUsed && phase == GamePhase.night;
  bool get witchCanPoison =>
      myRole == PlayerRole.witch &&
      !_witchPoisonUsed &&
      phase == GamePhase.night;

  int get _roleRevealSeconds => quickDemo ? 3 : settings.roleRevealSeconds;
  int get _nightSeconds => quickDemo ? 8 : settings.nightSeconds;
  int get _morningSeconds => quickDemo ? 3 : settings.morningSeconds;
  int get _discussionSeconds => quickDemo ? 18 : settings.discussionSeconds;
  int get _votingSeconds => quickDemo ? 10 : settings.votingSeconds;

  void _createPlayers(String playerName) {
    final size = settings.playerCount;
    final roles = <PlayerRole>[];
    final wolves = size >= 12 ? 3 : 2;
    roles.addAll(List.filled(wolves, PlayerRole.werewolf));
    roles.addAll([PlayerRole.seer, PlayerRole.doctor, PlayerRole.hunter]);
    if (size >= 9 && settings.includeWitch) roles.add(PlayerRole.witch);
    while (roles.length < size) {
      roles.add(PlayerRole.villager);
    }
    roles.shuffle(_random);
    final names = [..._botNames]..shuffle(_random);
    _players = [
      GamePlayer(
        id: 'human',
        name: playerName,
        role: roles.removeLast(),
        isHost: true,
        avatarSeed: _random.nextInt(1000),
      ),
      for (var index = 0; index < size - 1; index++)
        GamePlayer(
          id: 'bot-${index + 1}',
          name: names[index],
          role: roles[index],
          isBot: true,
          avatarSeed: _random.nextInt(1000),
        ),
    ];
    _messages.add(
      _systemMessage('Welcome to Moonfall. Your role is ${self.role!.label}.'),
    );
    if (isWerewolf) {
      final pack = _players
          .where(
            (player) =>
                player.role == PlayerRole.werewolf && player.id != self.id,
          )
          .map((player) => player.name)
          .join(', ');
      _messages.add(_systemMessage('Your pack: $pack', ChatChannel.wolves));
    }
  }

  void chooseTarget(String playerId) {
    if (phase != GamePhase.night &&
        phase != GamePhase.voting &&
        phase != GamePhase.hunter) {
      return;
    }
    if (myRole == PlayerRole.seer &&
        phase == GamePhase.night &&
        _seerUsedTonight) {
      return;
    }
    final target = _firstOrNull(
      _players.where((player) => player.id == playerId),
    );
    if (target == null || !target.alive) return;
    if (target.id == self.id &&
        !(phase == GamePhase.night && myRole == PlayerRole.doctor)) {
      return;
    }
    if (myRole == PlayerRole.doctor &&
        phase == GamePhase.night &&
        target.id == _lastDoctorTarget) {
      _setAnnouncement('The Doctor cannot protect the same player twice.');
      return;
    }
    setSelectedTarget(playerId);
  }

  void setSelectedTarget(String? playerId) {
    selectedTargetId = playerId;
    notifyListeners();
  }

  void submitNightAction({String? action}) {
    if ((phase != GamePhase.night && phase != GamePhase.hunter) ||
        selectedTargetId == null ||
        (myRole == PlayerRole.seer && _seerUsedTonight)) {
      return;
    }
    final target = _players.firstWhere(
      (player) => player.id == selectedTargetId,
    );
    if (myRole == PlayerRole.werewolf) {
      _wolfTargetId = target.id;
      _wolfVotes[self.id] = target.id;
      _sendSystem('The pack has chosen a target.', ChatChannel.wolves);
    } else if (myRole == PlayerRole.seer) {
      _seerUsedTonight = true;
      seerResult =
          '${target.name} is ${target.role == PlayerRole.werewolf ? 'a Werewolf' : 'Good'}.';
      _messages.add(
        GameChatMessage(
          id: _id(),
          senderId: 'system',
          senderName: 'Seer vision',
          text: seerResult!,
          channel: ChatChannel.ghosts,
          sentAt: DateTime.now(),
          system: true,
        ),
      );
    } else if (myRole == PlayerRole.doctor) {
      _doctorTargetId = target.id;
      _lastDoctorTarget = target.id;
      protectedTargetId = target.id;
      announcement = '${target.name} is protected tonight.';
    } else if (myRole == PlayerRole.witch && action == 'poison') {
      _witchPoisonUsed = true;
      _eliminate(target.id, 'The Witch used a poison potion.');
      _checkWin();
    } else if (myRole == PlayerRole.hunter && phase == GamePhase.hunter) {
      _resolveHunterShot(target.id);
      return;
    } else if (phase == GamePhase.voting) {
      _castVote(target.id);
      return;
    }
    nightAction = action ?? myRole.name;
    selectedTargetId = null;
    notifyListeners();
  }

  void useWitchHeal() {
    if (!witchCanHeal) return;
    _witchHealUsed = true;
    _witchHealedTonight = true;
    nightAction = 'heal';
    notifyListeners();
  }

  void useWitchPoison() {
    if (!witchCanPoison || selectedTargetId == null) return;
    submitNightAction(action: 'poison');
  }

  void skipVote() {
    if (phase != GamePhase.voting || !isAlive) return;
    _humanSkipped = true;
    selectedTargetId = null;
    _players =
        _players
            .map(
              (player) =>
                  player.id == self.id
                      ? player.copyWith(clearVote: true)
                      : player,
            )
            .toList();
    _refreshVoteCounts();
    _resolveVotes();
  }

  void confirmVote() {
    if (phase != GamePhase.voting || !isAlive) return;
    if (_humanSkipped) {
      _resolveVotes();
      return;
    }
    if (selectedTargetId == null) return;
    _castVote(selectedTargetId!);
    _resolveVotes();
  }

  void toggleMic() {
    isMicOn = !isMicOn;
    _players =
        _players
            .map(
              (player) =>
                  player.id == self.id
                      ? player.copyWith(isSpeaking: isMicOn)
                      : player,
            )
            .toList();
    notifyListeners();
  }

  bool sendChat(String text, ChatChannel channel) {
    final clean = text.trim();
    if (clean.isEmpty || clean.length > 240) return false;
    if (channel == ChatChannel.wolves && !canWolfChat) return false;
    if (channel == ChatChannel.ghosts && !canGhostChat) return false;
    if (channel == ChatChannel.public && !isAlive) return false;
    _messages.add(
      GameChatMessage(
        id: _id(),
        senderId: self.id,
        senderName: self.name,
        text: clean,
        channel: channel,
        sentAt: DateTime.now(),
      ),
    );
    if (channel == ChatChannel.public) _reactToPlayerMessage();
    notifyListeners();
    return true;
  }

  void sendReaction(String emoji, ChatChannel channel) =>
      sendChat(emoji, channel);

  void advancePhase() {
    switch (phase) {
      case GamePhase.roleReveal:
        _beginNight();
        break;
      case GamePhase.night:
        _resolveNight();
        break;
      case GamePhase.morning:
        _beginDiscussion();
        break;
      case GamePhase.discussion:
        _beginVoting();
        break;
      case GamePhase.voting:
        _resolveVotes();
        break;
      case GamePhase.hunter:
        _resolveHunterTimeout();
        break;
      case GamePhase.lobby:
      case GamePhase.finished:
        break;
    }
  }

  void _beginNight() {
    if (_checkWin()) return;
    round = phase == GamePhase.roleReveal ? 1 : round + 1;
    _protectionRevealTimer?.cancel();
    _protectionRevealTimer = null;
    protectedTargetId = null;
    _witchHealedTonight = false;
    _seerUsedTonight = false;
    _wolfVotes.clear();
    for (final wolf in _players.where(
      (player) =>
          player.alive && player.isBot && player.role == PlayerRole.werewolf,
    )) {
      final target = _chooseTarget(wolf.id, excludeWerewolves: true);
      if (target != null) _wolfVotes[wolf.id] = target.id;
    }
    _wolfTargetId = null;
    _doctorTargetId = null;
    _humanSkipped = false;
    selectedTargetId = null;
    nightAction = null;
    seerResult = null;
    _enterPhase(
      GamePhase.night,
      _nightSeconds,
      _resolveNight,
      line: 'Night $round falls. Special roles, wake up.',
    );
    _scheduleBotComment();
  }

  void _resolveNight() {
    if (phase != GamePhase.night) return;
    final wolves = _players.where(
      (player) => player.alive && player.role == PlayerRole.werewolf,
    );
    final botSeer = _firstOrNull(
      _players.where(
        (player) =>
            player.alive && player.isBot && player.role == PlayerRole.seer,
      ),
    );
    final seerTarget = _chooseTarget(botSeer?.id);
    if (seerTarget?.role == PlayerRole.werewolf) {
      _suspicion.update(
        seerTarget!.id,
        (value) => value + 3,
        ifAbsent: () => 3,
      );
    }
    for (final wolf in wolves) {
      if (!_wolfVotes.containsKey(wolf.id)) {
        final target = _chooseTarget(wolf.id, excludeWerewolves: true);
        if (target != null) _wolfVotes[wolf.id] = target.id;
      }
    }
    final wolfCounts = <String, int>{};
    for (final targetId in _wolfVotes.values) {
      wolfCounts.update(targetId, (count) => count + 1, ifAbsent: () => 1);
    }
    final rankedVotes =
        wolfCounts.entries.toList()
          ..sort((first, second) => second.value.compareTo(first.value));
    _wolfTargetId = rankedVotes.isEmpty ? null : rankedVotes.first.key;
    if (_doctorTargetId == null) {
      _doctorTargetId = _chooseDoctorTarget();
    }
    if (_doctorTargetId != null) _lastDoctorTarget = _doctorTargetId;
    final savedByWitch = _witchHealedTonight;
    final botWitch = _firstOrNull(
      _players.where(
        (player) =>
            player.alive && player.isBot && player.role == PlayerRole.witch,
      ),
    );
    final botHealed =
        botWitch != null &&
        _wolfTargetId != null &&
        (botWitch.id == _wolfTargetId || (_suspicion[_wolfTargetId] ?? 0) >= 3);
    final victimId = _wolfTargetId;
    if (victimId != null &&
        victimId != _doctorTargetId &&
        !savedByWitch &&
        !botHealed) {
      _eliminate(victimId, 'The wolves struck during the night.');
      final victim = _players.firstWhere((player) => player.id == victimId);
      announcement = '${victim.name} was eliminated overnight.';
      _messages.add(_systemMessage(announcement!));
      if (_pendingHunterId != null) {
        _startHunterTurn();
        return;
      }
    } else {
      announcement = 'Peaceful night — no one was eliminated.';
      _messages.add(_systemMessage(announcement!));
    }
    if (botWitch != null && _random.nextInt(5) == 0) {
      final poisonTarget = _chooseTarget(botWitch.id, excludeWerewolves: true);
      if (poisonTarget != null) {
        _eliminate(poisonTarget.id, 'The Witch used a poison potion.');
        _messages.add(
          _systemMessage('${poisonTarget.name} was struck by a poison potion.'),
        );
        if (_pendingHunterId != null) {
          _startHunterTurn();
          return;
        }
      }
    }
    _beginMorning();
  }

  void _beginMorning() {
    if (phase == GamePhase.finished) return;
    _enterPhase(GamePhase.morning, _morningSeconds, _beginDiscussion);
    if (protectedTargetId != null) {
      _protectionRevealTimer?.cancel();
      _protectionRevealTimer = Timer(const Duration(seconds: 3), () {
        protectedTargetId = null;
        notifyListeners();
      });
    }
    _checkWin();
  }

  void _beginDiscussion() {
    if (_checkWin()) return;
    _enterPhase(
      GamePhase.discussion,
      _discussionSeconds,
      _beginVoting,
      line: 'Day $round begins. Share what you know.',
    );
    _scheduleBotComment();
  }

  void _beginVoting() {
    if (_checkWin()) return;
    _humanSkipped = false;
    _players =
        _players
            .map((player) => player.copyWith(voteCount: 0, clearVote: true))
            .toList();
    _castBotVotes();
    _enterPhase(
      GamePhase.voting,
      _votingSeconds,
      _resolveVotes,
      line: 'Time to vote. Who do you suspect?',
    );
  }

  void _castVote(String targetId) {
    if (phase != GamePhase.voting) return;
    _players =
        _players.map((player) {
          if (!player.alive) return player;
          if (player.id == self.id) {
            return player.copyWith(votedFor: targetId);
          }
          return player;
        }).toList();
    selectedTargetId = targetId;
    _refreshVoteCounts();
    notifyListeners();
  }

  void _castBotVotes() {
    final bots = _players.where((player) => player.isBot && player.alive);
    for (final bot in bots) {
      final target = _chooseTarget(
        bot.id,
        excludeWerewolves: bot.role != PlayerRole.werewolf,
      );
      if (target == null) continue;
      _suspicion.update(target.id, (value) => value + 1, ifAbsent: () => 1);
      _players =
          _players
              .map(
                (player) =>
                    player.id == bot.id
                        ? player.copyWith(votedFor: target.id)
                        : player,
              )
              .toList();
    }
    _refreshVoteCounts();
  }

  void _resolveVotes() {
    if (phase != GamePhase.voting) return;
    if (!_humanSkipped && self.votedFor == null && selectedTargetId != null) {
      _players =
          _players
              .map(
                (player) =>
                    player.id == self.id
                        ? player.copyWith(votedFor: selectedTargetId)
                        : player,
              )
              .toList();
      _suspicion.update(
        selectedTargetId!,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
    }
    _refreshVoteCounts();
    final counts = <String, int>{};
    for (final player in _players.where((player) => player.alive)) {
      final vote = player.votedFor;
      if (vote != null)
        counts.update(vote, (value) => value + 1, ifAbsent: () => 1);
    }
    final topCount = counts.values.isEmpty ? 0 : counts.values.reduce(max);
    final leaders =
        counts.entries
            .where((entry) => entry.value == topCount && topCount > 0)
            .map((entry) => entry.key)
            .toList();
    final skipCount = _humanSkipped ? 1 : 0;
    if (leaders.length != 1 || (topCount > 0 && skipCount >= topCount)) {
      announcement =
          skipCount > 0 && skipCount >= topCount
              ? 'Skip votes prevailed. No one is eliminated.'
              : 'The vote is tied. No one is eliminated.';
      _messages.add(_systemMessage(announcement!));
      _beginNight();
      return;
    }
    final victimId = leaders.single;
    final victim = _players.firstWhere((player) => player.id == victimId);
    _eliminate(victimId, '${victim.name} was voted out.');
    announcement =
        '${victim.name} was voted out. They were ${victim.role!.label}.';
    _messages.add(_systemMessage(announcement!));
    if (_pendingHunterId != null) {
      _startHunterTurn();
      return;
    }
    if (!_checkWin()) _beginNight();
  }

  void _refreshVoteCounts() {
    final counts = <String, int>{};
    for (final player in _players.where((player) => player.alive)) {
      final targetId = player.votedFor;
      if (targetId != null) {
        counts.update(targetId, (value) => value + 1, ifAbsent: () => 1);
      }
    }
    _players =
        _players
            .map((player) => player.copyWith(voteCount: counts[player.id] ?? 0))
            .toList();
  }

  void _startHunterTurn() {
    _enterPhase(
      GamePhase.hunter,
      10,
      _resolveHunterTimeout,
      line: 'The Hunter has 10 seconds to take a shot!',
    );
    if (_pendingHunterId != 'human') {
      Timer(const Duration(milliseconds: 900), _resolveHunterTimeout);
    }
  }

  void _resolveHunterTimeout() {
    if (phase != GamePhase.hunter) return;
    final target = _chooseTarget(_pendingHunterId);
    if (target != null)
      _eliminate(target.id, 'The Hunter took one final shot.');
    _pendingHunterId = null;
    if (!_checkWin()) _beginNight();
  }

  void _resolveHunterShot(String targetId) {
    if (phase != GamePhase.hunter) return;
    _eliminate(targetId, 'The Hunter took one final shot.');
    _pendingHunterId = null;
    if (!_checkWin()) _beginNight();
  }

  void _eliminate(String playerId, String reason) {
    final victim = _players.firstWhere((player) => player.id == playerId);
    if (!victim.alive) return;
    _players =
        _players
            .map(
              (player) =>
                  player.id == playerId
                      ? player.copyWith(alive: false, isSpeaking: false)
                      : player,
            )
            .toList();
    announcement = reason;
    if (victim.role == PlayerRole.hunter) _pendingHunterId = victim.id;
  }

  bool _checkWin() {
    final alive = _players.where((player) => player.alive).toList();
    final wolves =
        alive.where((player) => player.role == PlayerRole.werewolf).length;
    final good = alive.length - wolves;
    if (wolves == 0) {
      _finish('Villagers', 'The village is safe!');
      return true;
    }
    if (wolves >= good) {
      _finish('Werewolves', 'The werewolves have taken over the village.');
      return true;
    }
    return false;
  }

  void _finish(String team, String message) {
    phase = GamePhase.finished;
    winningTeam = team;
    winner = message;
    _phaseTimer?.cancel();
    final scores = <String, int>{};
    for (final player in _players) {
      scores[player.id] =
          (player.alive ? 2 : 0) +
          _suspicion.entries
              .where((entry) => entry.key == player.id)
              .fold(0, (total, entry) => total + entry.value);
    }
    mvpId = scores.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    _messages.add(_systemMessage(message));
    notifyListeners();
  }

  void _enterPhase(
    GamePhase next,
    int seconds,
    VoidCallback onComplete, {
    String? line,
  }) {
    _phaseTimer?.cancel();
    phase = next;
    secondsLeft = seconds;
    if (line != null) _messages.add(_systemMessage(line));
    _phaseTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (secondsLeft <= 1) {
        timer.cancel();
        onComplete();
      } else {
        secondsLeft--;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  GamePlayer? _chooseTarget(String? actorId, {bool excludeWerewolves = false}) {
    final candidates =
        _players.where((player) {
          if (!player.alive || player.id == actorId) return false;
          if (excludeWerewolves && player.role == PlayerRole.werewolf)
            return false;
          return true;
        }).toList();
    if (candidates.isEmpty) return null;
    candidates.shuffle(_random);
    candidates.sort((a, b) {
      return (_suspicion[b.id] ?? 0).compareTo(_suspicion[a.id] ?? 0);
    });
    return candidates.first;
  }

  String? _chooseDoctorTarget() {
    final doctor = _firstOrNull(
      _players.where(
        (player) => player.alive && player.role == PlayerRole.doctor,
      ),
    );
    if (doctor == null) return null;
    if (doctor.id == 'human' && _doctorTargetId != null) return _doctorTargetId;
    final candidates = _players.where(
      (player) =>
          player.alive &&
          player.id != doctor.id &&
          player.id != _lastDoctorTarget &&
          player.role != PlayerRole.werewolf,
    );
    return candidates.isEmpty ? null : candidates.first.id;
  }

  void _reactToPlayerMessage() {
    final bot = _firstOrNull(
      _players.where((player) => player.isBot && player.alive),
    );
    if (bot == null) return;
    const replies = [
      'That is suspicious…',
      'I have a bad feeling about this.',
      'Let’s hear everyone out first.',
      'We should compare notes before the vote.',
    ];
    _messages.add(
      GameChatMessage(
        id: _id(),
        senderId: bot.id,
        senderName: bot.name,
        text: replies[_random.nextInt(replies.length)],
        channel: ChatChannel.public,
        sentAt: DateTime.now(),
      ),
    );
  }

  void _scheduleBotComment() {
    final bot = _firstOrNull(
      _players.where((player) => player.isBot && player.alive),
    );
    if (bot == null) return;
    Timer(const Duration(milliseconds: 1300), () {
      if (phase != GamePhase.discussion && phase != GamePhase.night) return;
      final words =
          phase == GamePhase.night
              ? 'The village is quiet…'
              : 'I noticed ${_mostSuspiciousPlayer?.name ?? 'someone'} acting strange.';
      _messages.add(
        GameChatMessage(
          id: _id(),
          senderId: bot.id,
          senderName: bot.name,
          text: words,
          channel:
              phase == GamePhase.night
                  ? ChatChannel.wolves
                  : ChatChannel.public,
          sentAt: DateTime.now(),
        ),
      );
      notifyListeners();
    });
  }

  GamePlayer? get _mostSuspiciousPlayer {
    final sorted =
        _players.where((player) => player.alive).toList()..sort(
          (a, b) => (_suspicion[b.id] ?? 0).compareTo(_suspicion[a.id] ?? 0),
        );
    return sorted.isEmpty ? null : sorted.first;
  }

  void _setAnnouncement(String value) {
    announcement = value;
    notifyListeners();
  }

  GameChatMessage _systemMessage(
    String text, [
    ChatChannel channel = ChatChannel.public,
  ]) => GameChatMessage(
    id: _id(),
    senderId: 'system',
    senderName: 'Village',
    text: text,
    channel: channel,
    sentAt: DateTime.now(),
    system: true,
  );

  void _sendSystem(String text, ChatChannel channel) {
    _messages.add(_systemMessage(text, channel));
    notifyListeners();
  }

  String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(9999)}';

  @override
  void dispose() {
    _phaseTimer?.cancel();
    _protectionRevealTimer?.cancel();
    super.dispose();
  }
}

T? _firstOrNull<T>(Iterable<T> items) {
  for (final item in items) {
    return item;
  }
  return null;
}
