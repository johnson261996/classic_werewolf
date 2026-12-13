enum PlayerRole { werewolf, villager, seer, doctor, hunter, witch }

extension PlayerRoleInfo on PlayerRole {
  String get label => switch (this) {
    PlayerRole.werewolf => 'Werewolf',
    PlayerRole.villager => 'Villager',
    PlayerRole.seer => 'Seer',
    PlayerRole.doctor => 'Doctor',
    PlayerRole.hunter => 'Hunter',
    PlayerRole.witch => 'Witch',
  };

  String get team => this == PlayerRole.werewolf ? 'Werewolf pack' : 'Village';

  String get description => switch (this) {
    PlayerRole.werewolf =>
      'Work with your pack to remove villagers each night.',
    PlayerRole.villager =>
      'Listen carefully, find the wolves, and vote together.',
    PlayerRole.seer => 'Each night, learn whether one player is a Werewolf.',
    PlayerRole.doctor => 'Protect a player from the wolves each night.',
    PlayerRole.hunter => 'If eliminated, take one other player down with you.',
    PlayerRole.witch => 'Use one heal potion and one poison potion wisely.',
  };
}

enum GamePhase {
  lobby,
  roleReveal,
  night,
  morning,
  discussion,
  voting,
  hunter,
  finished,
}

extension GamePhaseInfo on GamePhase {
  String get label => switch (this) {
    GamePhase.lobby => 'Lobby',
    GamePhase.roleReveal => 'Role reveal',
    GamePhase.night => 'Night',
    GamePhase.morning => 'Morning',
    GamePhase.discussion => 'Discussion',
    GamePhase.voting => 'Voting',
    GamePhase.hunter => 'Hunter shot',
    GamePhase.finished => 'Game over',
  };

  bool get isNight => this == GamePhase.night;
}

enum ChatChannel { public, wolves, ghosts }

class RoomSettings {
  const RoomSettings({
    this.playerCount = 6,
    this.includeWitch = false,
    this.roleRevealSeconds = 5,
    this.nightSeconds = 25,
    this.morningSeconds = 8,
    this.discussionSeconds = 60,
    this.votingSeconds = 20,
  });

  final int playerCount;
  final bool includeWitch;
  final int roleRevealSeconds;
  final int nightSeconds;
  final int morningSeconds;
  final int discussionSeconds;
  final int votingSeconds;

  RoomSettings copyWith({
    int? playerCount,
    bool? includeWitch,
    int? roleRevealSeconds,
    int? nightSeconds,
    int? morningSeconds,
    int? discussionSeconds,
    int? votingSeconds,
  }) => RoomSettings(
    playerCount: playerCount ?? this.playerCount,
    includeWitch: includeWitch ?? this.includeWitch,
    roleRevealSeconds: roleRevealSeconds ?? this.roleRevealSeconds,
    nightSeconds: nightSeconds ?? this.nightSeconds,
    morningSeconds: morningSeconds ?? this.morningSeconds,
    discussionSeconds: discussionSeconds ?? this.discussionSeconds,
    votingSeconds: votingSeconds ?? this.votingSeconds,
  );

  Map<String, Object> toJson() => {
    'playerCount': playerCount,
    'includeWitch': includeWitch,
    'timers': {
      'roleReveal': roleRevealSeconds,
      'night': nightSeconds,
      'morning': morningSeconds,
      'discussion': discussionSeconds,
      'voting': votingSeconds,
    },
  };
}

class GamePlayer {
  const GamePlayer({
    required this.id,
    required this.name,
    this.role,
    this.alive = true,
    this.isBot = false,
    this.isHost = false,
    this.isSpeaking = false,
    this.voteCount = 0,
    this.votedFor,
    this.avatarSeed = 0,
  });

  final String id;
  final String name;
  final PlayerRole? role;
  final bool alive;
  final bool isBot;
  final bool isHost;
  final bool isSpeaking;
  final int voteCount;
  final String? votedFor;
  final int avatarSeed;

  GamePlayer copyWith({
    String? name,
    PlayerRole? role,
    bool clearRole = false,
    bool? alive,
    bool? isBot,
    bool? isHost,
    bool? isSpeaking,
    int? voteCount,
    String? votedFor,
    bool clearVote = false,
    int? avatarSeed,
  }) => GamePlayer(
    id: id,
    name: name ?? this.name,
    role: clearRole ? null : (role ?? this.role),
    alive: alive ?? this.alive,
    isBot: isBot ?? this.isBot,
    isHost: isHost ?? this.isHost,
    isSpeaking: isSpeaking ?? this.isSpeaking,
    voteCount: voteCount ?? this.voteCount,
    votedFor: clearVote ? null : (votedFor ?? this.votedFor),
    avatarSeed: avatarSeed ?? this.avatarSeed,
  );

  factory GamePlayer.fromJson(Map<String, dynamic> json) => GamePlayer(
    id: json['id']?.toString() ?? json['playerId']?.toString() ?? '',
    name: json['name']?.toString() ?? 'Player',
    role: _parseRole(json['role']),
    alive: json['alive'] != false && json['isAlive'] != false,
    isBot: json['isBot'] == true || json['bot'] == true,
    isHost: json['isHost'] == true || json['host'] == true,
    isSpeaking: json['isSpeaking'] == true,
    voteCount:
        json['voteCount'] is num ? (json['voteCount'] as num).toInt() : 0,
    votedFor: json['votedFor']?.toString(),
    avatarSeed:
        json['avatarSeed'] is num ? (json['avatarSeed'] as num).toInt() : 0,
  );

  static PlayerRole? _parseRole(Object? value) {
    if (value is! String) return null;
    if (value.toLowerCase() == 'wolf') return PlayerRole.werewolf;
    for (final role in PlayerRole.values) {
      if (role.name == value.toLowerCase()) return role;
    }
    return null;
  }
}

class GameChatMessage {
  const GameChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.channel,
    required this.sentAt,
    this.system = false,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final ChatChannel channel;
  final DateTime sentAt;
  final bool system;

  factory GameChatMessage.fromJson(Map<String, dynamic> json) {
    final channelName = json['channel']?.toString();
    final rawSentAt = json['sentAt'];
    final sentAt = switch (rawSentAt) {
      num value => DateTime.fromMillisecondsSinceEpoch(value.toInt()),
      String value => DateTime.tryParse(value) ?? DateTime.now(),
      _ => DateTime.now(),
    };
    return GameChatMessage(
      id: json['id']?.toString() ?? '',
      senderId:
          json['senderId']?.toString() ?? json['playerId']?.toString() ?? '',
      senderName:
          json['senderName']?.toString() ?? json['name']?.toString() ?? '',
      text: json['text']?.toString() ?? json['message']?.toString() ?? '',
      channel: switch (channelName) {
        'wolves' => ChatChannel.wolves,
        'ghost' || 'ghosts' => ChatChannel.ghosts,
        _ => ChatChannel.public,
      },
      sentAt: sentAt,
      system: json['system'] == true,
    );
  }
}
