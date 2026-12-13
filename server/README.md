# Classic Werewolf server

This is the Node.js backend only. Socket.IO is the authoritative game server; rooms and active games are held in memory. Firebase is optional and is never required to start or play. Install and run from this directory:

```sh
npm install
npm test
npm start
```

Copy `.env.example` to `.env` to configure the port, allowed client origin, or optional persistence. `GET /health` returns a basic process health response. The default port is `3000`.

## Socket protocol

All payloads and acknowledgements are JSON maps. Room-scoped client emits include `roomCode` (a six-character code). Player IDs are strings assigned by the server; identity is bound to the socket after creating/joining, so clients must not supply a trusted player ID. Create/join/quick-match acknowledgements return `{ ok, roomCode, playerId, rejoinToken, snapshot }`; rejoin omits the token. Other successful acknowledgements return `{ ok, ...result }`. The optional Socket.IO acknowledgement callback receives `{ "ok": true, ... }` or `{ "ok": false, "error": "..." }`. Rejected requests also emit `game:error` to the requesting socket.

### Client emits

| Event | Payload |
| --- | --- |
| `room:create` | `{ "name": string, "capacity"?: 6\|9\|12, "witchEnabled"?: boolean, "roles"?: { "wolves"?: integer, "seer"?: boolean, "doctor"?: boolean, "hunter"?: boolean, "witch"?: boolean }, "timers"?: { "roleReveal"?: seconds, "night"?: seconds, "discussion"?: seconds, "voting"?: seconds, "morning"?: seconds } }` |
| `room:join` | `{ "roomCode": string, "name": string }` |
| `room:quickMatch` | `{ "name": string, "capacity"?: 6\|9\|12, "witchEnabled"?: boolean, "roles"?: roles, "timers"?: timers }`; joins an open lobby or creates one |
| `room:rejoin` | `{ "roomCode": string, "rejoinToken": string }`; token is returned by create/join and should be stored privately by the client |
| `room:leave` | `{ "roomCode": string }`; removes this socket's player seat and leaves the Socket.IO room |
| `lobby:settings` | `{ "roomCode": string, "settings": { "capacity"?: 6\|9\|12, "witchEnabled"?: boolean, "roles"?: roles, "timers"?: timers } }`; host only, lobby only |
| `lobby:addBots` | `{ "roomCode": string, "count": integer }`; host only, lobby only |
| `game:start` | `{ "roomCode": string, "bots"?: integer }`; host only; optional bots fill remaining seats, and the room must be full |
| `game:action` | `{ "roomCode": string, "targetId"?: string, "skip"?: boolean, "heal"?: boolean, "poisonTargetId"?: string }`; action is role/phase-specific (details below) |
| `chat:send` | `{ "roomCode": string, "message": string, "channel"?: "public"\|"wolves"\|"ghosts" }` |
| `game:discussion` | `{ "roomCode": string }`; host may manually start discussion during the morning phase; normally the server timer does this |

Every room has capacity 6, 9, or 12. Timer ranges in seconds: role reveal 3–15, night 10–180, discussion 10–300, voting 10–180, morning 3–60. Defaults are 5/30/45/30/8. Role settings are optional; defaults are 2/2/3 wolves at capacities 6/9/12, seer, doctor, hunter, optional witch, and villagers for remaining seats. Wolf count must be at least one and below half the capacity, and settings must leave at least one villager seat. Role toggles default to enabled for seer, doctor, and hunter; the witch defaults to disabled and requires 9+ seats. `witchEnabled` is a convenience alias for `roles.witch`.

### Server events

| Event | Payload / delivery |
| --- | --- |
| `room:snapshot` | Public room state: `{ roomCode, code, phase, round, hostId, settings: { capacity, witchEnabled, roles: { wolves, seer, doctor, hunter, witch }, timers: { roleReveal, night, discussion, voting, morning } }, deadline, players: [{ id, name, bot, connected, alive, host, voteCount }] }`. `phase` is `lobby`, `roleReveal`, `night`, `morning`, `discussion`, `voting`, `hunter`, or `ended`; `deadline` is a Unix-millisecond timestamp or `null`. Roles are never included until the game has ended. `voteCount` contains aggregate target tallies only during voting; individual ballots are never published. |
| `lobby:updated` | Same public state as `room:snapshot`, emitted for lobby changes. |
| `game:role` | **Private to the owning socket only:** `{ roomCode, role, round }`; `role` is `wolf`, `seer`, `doctor`, `hunter`, `witch`, or `villager`. Rejoin sends the same player's role privately. |
| `game:phase` | `{ roomCode, phase, round, deadline, duration }`; `deadline` is a Unix timestamp in milliseconds. |
| `game:actionResult` | **Private to the acting socket.** Accepted actions use `{ roomCode, kind: "accepted", accepted: true }`. Seer results use `{ kind: "investigation", targetId, name, faction: "wolf"\|"village" }`; hunter prompt uses `{ kind: "hunter", targets: [{ id, name }] }`. |
| `game:announce` | Public phase results. Elimination: `{ playerId, name, source }`; disconnect: `{ kind: "disconnect", playerId }`; morning: `{ eliminated: [{ id, name }], round }`; vote: `{ counts, eliminated: [playerId], tied }`; hunter window: `{ playerId, seconds: 10 }`. |
| `chat:message` | `{ roomCode, channel, playerId, name, message, sentAt }`; delivered only to the channel audience. |
| `game:ended` | `{ roomCode, winner: "wolves"\|"village", round, endedAt: unixMilliseconds, mvp: { playerId, name }\|null, players: [{ playerId, name, role, alive, bot }] }`; roles are revealed at game end. |
| `game:error` | `{ roomCode: string|null, message: string }`, private to the requesting socket. |

### Actions, phases, chat

- Wolves submit `targetId` at night. The server resolves wolf plurality; tied targets are broken by tally insertion order. Wolves cannot target another wolf.
- Seer submits `targetId`; the faction result is private. Doctor submits `targetId` and cannot protect the same target on consecutive nights.
- In 9+ rooms with the witch enabled, the witch can use `heal: true` to save the wolf target and/or `poisonTargetId` to eliminate another living player. Each potion can be used once.
- A hunter eliminated by night or vote receives a 10-second private shot window and can submit `targetId` or `{ "skip": true }`.
- The game begins with a timed role-reveal phase, then moves to night. Living players vote with `targetId` or `{ "skip": true }`. A tie or skip plurality eliminates nobody. Timers are server-owned; actions may resolve a phase early when all living human roles have acted. Voting snapshots expose aggregate target counts, not individual ballots.
- Bots fill seats for solo testing and make bounded random legal choices during night and voting, allowing solo rooms to progress. A bot-only witch can wait until the night timer expires.
- Public chat is for living players in lobby/morning/discussion/voting. Wolf chat is restricted to living wolves during night/discussion. Ghost chat is restricted to eliminated players before game end. Messages are limited to 500 characters.
- Disconnected players can rejoin for 60 seconds with their token. After grace expires they leave the lobby or are eliminated from an active game.
- `room:leave` is an explicit departure: it removes the player's seat immediately, transfers host to a remaining human if needed, updates the remaining clients' snapshot, and disposes rooms with no remaining human seats (including orphaned bot-only rooms). An active departure can trigger a win check; any pending hunter shot from the departing player is skipped.

## Optional Firestore summaries

Firestore writes are disabled unless `FIREBASE_SERVICE_ACCOUNT_JSON` is set or Application Default Credentials are detectable (for example `GOOGLE_APPLICATION_CREDENTIALS`, local gcloud ADC, or a supported Google runtime). Missing/invalid Firebase setup does not prevent server startup or gameplay. When enabled, completed-game summaries are written to `gameSummaries`; they contain winner, round, completion time, MVP, and player count only. Per-player roles and full role snapshots are never persisted.
