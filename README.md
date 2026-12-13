# Moonfall — Classic Werewolf

A mobile-first Flutter social deduction game with offline solo play, AI bots, private rooms, and authoritative Socket.IO multiplayer.

## Features

- Play solo against bots without starting a server.
- Create or join 6-, 9-, and 12-player rooms; hosts can fill seats with bots.
- Werewolf, Villager, Seer, Doctor, Hunter, and optional Witch roles.
- Server-managed role reveals, day/night phases, deadlines, night actions, voting, eliminations, and win checks.
- Public, private Werewolf, and eliminated-player chat.
- Optional Firebase/Firestore persistence for completed-game summaries only.

## Project layout

```text
lib/
  main.dart
  models/game_models.dart
  screens/                  Home, lobby, and game interfaces
  services/                 Solo engine and Socket.IO client
  theme/app_theme.dart
server/
  src/game.js               Authoritative game rules and room state
  src/index.js              Socket.IO event handlers and HTTP health route
  src/persistence.js        Optional Firestore summary persistence
  test/                     Node.js game-engine tests
test/                       Flutter widget tests
```

## Run the Flutter app

Install Flutter and the project dependencies, then run:

```sh
flutter pub get
flutter run
```

The app starts with a playable solo demo. To use the multiplayer buttons, start the game server and point the client at it. `GAME_SERVER_URL` defaults to `http://localhost:3000`; on a physical phone, use the development machine's LAN address instead of `localhost`.

```sh
flutter run --dart-define=GAME_SERVER_URL=http://localhost:3000
```

## Run the multiplayer server

Requires Node.js 18 or newer:

```sh
cd server
npm install
npm test
npm start
```

The server listens on port `3000` by default and exposes `GET /health`. Copy `server/.env.example` to `server/.env` to configure the port, client origin, or Firebase persistence. The Socket.IO server is authoritative for multiplayer state; active rooms are held in memory and are lost when the process stops. See [server/README.md](server/README.md) for the event contract and configuration details.

## Firebase persistence (optional)

Firebase is not required for local or multiplayer games. To persist completed-game summaries, configure `FIREBASE_SERVICE_ACCOUNT_JSON` or Application Default Credentials as described in `server/.env.example`. Only the winner, round, completion time, MVP, and player count are saved; secret role assignments are not persisted.

## Validate

```sh
flutter analyze
flutter test
```

Run `npm test` from the `server` directory to test the backend engine.
