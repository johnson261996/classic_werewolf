'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { WerewolfGame } = require('../src/game');

function createFullRoom(capacity = 6) {
  const game = new WerewolfGame({ randomInt: (max) => max - 1 });
  const created = game.createRoom({ socketId: 'human-socket', name: 'Human', capacity });
  game.addBots(game.requireRoom(created.room.code), capacity - 1);
  return { game, created, room: game.requireRoom(created.room.code) };
}

test('role assignments are private and omitted from active room snapshots', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const privateEvents = [];
  game.on('private', (event) => privateEvents.push(event));
  const snapshot = game.startGame(room.code, created.player.playerId);
  assert.equal(snapshot.phase, 'roleReveal');
  assert.ok(snapshot.players.every((player) => !Object.hasOwn(player, 'role')));
  const roleEvent = privateEvents.find((event) => event.socketId === 'human-socket' && event.event === 'game:role');
  assert.ok(roleEvent);
  assert.ok(['wolf', 'seer', 'doctor', 'hunter', 'villager'].includes(roleEvent.data.role));
  assert.equal(Object.hasOwn(snapshot.players[0], 'rejoinToken'), false);
});

test('actions are rejected in the wrong phase and for roles without a night action', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  assert.throws(() => game.act(room.code, created.player.playerId, { targetId: 'nobody' }), /not valid in this phase/i);
  room.phase = 'night';
  const player = room.players.get(created.player.playerId);
  player.role = 'villager';
  player.alive = true;
  assert.throws(() => game.act(room.code, player.id, { targetId: 'someone' }), /No night action/i);
});

test('voting ties eliminate nobody and parity checks resolve wins', (t) => {
  const { game, room } = createFullRoom();
  t.after(() => game.destroy());
  game.startGame(room.code, room.hostId);
  const players = [...room.players.values()];
  players.forEach((player, index) => { player.role = index === 0 ? 'wolf' : 'villager'; });
  room.phase = 'voting';
  room.votes.set(players[0].id, players[1].id);
  room.votes.set(players[1].id, players[0].id);
  room.votes.set(players[2].id, players[1].id);
  room.votes.set(players[3].id, players[0].id);
  room.votes.set(players[4].id, 'skip');
  room.votes.set(players[5].id, 'skip');
  game.resolveVote(room);
  assert.equal(players.filter((player) => player.alive).length, 6);
  assert.equal(room.phase, 'night');
  assert.equal(game.getWinner(room), null);
  players.slice(1).forEach((player) => { player.alive = false; });
  assert.equal(game.getWinner(room), 'wolves');
  players[0].alive = false;
  assert.equal(game.getWinner(room), 'village');
});

test('active voting snapshots expose aggregate counts without individual ballots', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const players = [...room.players.values()];
  room.phase = 'voting';
  room.votes.set(players[0].id, players[1].id);
  room.votes.set(players[2].id, players[1].id);

  const snapshot = game.publicRoom(room);
  const target = snapshot.players.find((player) => player.id === players[1].id);
  assert.equal(target.voteCount, 2);
  assert.equal(Object.hasOwn(target, 'votedFor'), false);
});

test('an eliminated living socket can use the hunter shot during its window', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const hunter = room.players.get(created.player.playerId);
  const players = [...room.players.values()];
  hunter.role = 'hunter';
  hunter.alive = false;
  room.phase = 'hunter';
  room.pendingHunter = hunter.id;
  players.filter((player) => player !== hunter).forEach((player, index) => {
    player.role = index === 0 ? 'wolf' : 'villager';
  });
  const target = players.find((player) => player !== hunter && player.role === 'villager');
  assert.deepEqual(game.act(room.code, hunter.id, { targetId: target.id }), { accepted: true });
  assert.equal(target.alive, false);
});

test('doctor cannot protect the same target on consecutive nights', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const doctor = room.players.get(created.player.playerId);
  const targets = [...room.players.values()].filter((player) => player !== doctor);
  doctor.role = 'doctor';
  room.phase = 'night';
  room.lastDoctorTarget = targets[0].id;
  assert.throws(() => game.act(room.code, doctor.id, { targetId: targets[0].id }), /different target/i);
  assert.deepEqual(game.act(room.code, doctor.id, { targetId: targets[1].id }), { accepted: true });
});

test('doctor protection prevents the werewolf night elimination', (t) => {
  const { game, room } = createFullRoom();
  t.after(() => game.destroy());
  const players = [...room.players.values()];
  const wolf = players[0];
  const doctor = players[1];
  const protectedPlayer = players[2];
  players.forEach((player) => {
    player.role = player === wolf ? 'wolf' : player === doctor ? 'doctor' : 'villager';
  });
  room.phase = 'night';
  room.actions.wolf = new Map([[wolf.id, protectedPlayer.id]]);
  room.actions.doctor = protectedPlayer.id;

  game.resolveNight(room);

  assert.equal(protectedPlayer.alive, true);
  assert.equal(room.phase, 'morning');
});

test('werewolf vote tallies are sent privately to the pack', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const players = [...room.players.values()];
  const wolf = room.players.get(created.player.playerId);
  wolf.role = 'wolf';
  players[1].role = 'wolf';
  for (const player of players.slice(2)) player.role = 'villager';
  room.phase = 'night';
  const privateEvents = [];
  const roomEvents = [];
  game.on('private', (event) => privateEvents.push(event));
  game.on('room', (event) => roomEvents.push(event));

  game.act(room.code, wolf.id, { targetId: players[2].id });

  const tally = privateEvents.find(
    (event) =>
      event.socketId === 'human-socket' &&
      event.event === 'game:actionResult' &&
      event.data.kind === 'wolfVotes',
  );
  assert.equal(tally.data.votesCast, 1);
  assert.equal(tally.data.votesNeeded, 2);
  assert.deepEqual(tally.data.targets, [{ targetId: players[2].id, count: 1 }]);
  assert.equal(
    roomEvents.some((event) => event.data.kind === 'wolfVotes'),
    false,
  );
});

test('doctor gets private confirmation for the protected target', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const doctor = room.players.get(created.player.playerId);
  const players = [...room.players.values()];
  const target = players[2];
  doctor.role = 'doctor';
  players[1].role = 'wolf';
  for (const player of players.slice(2)) player.role = 'villager';
  room.phase = 'night';
  const privateEvents = [];
  game.on('private', (event) => privateEvents.push(event));

  game.act(room.code, doctor.id, { targetId: target.id });

  const confirmation = privateEvents.find(
    (event) =>
      event.socketId === 'human-socket' &&
      event.event === 'game:actionResult' &&
      event.data.kind === 'doctorProtection',
  );
  assert.equal(confirmation.data.targetId, target.id);
  assert.equal(confirmation.data.name, target.name);
});

test('seer can investigate only once per night', (t) => {
  const { game, created, room } = createFullRoom();
  t.after(() => game.destroy());
  const players = [...room.players.values()];
  const seer = room.players.get(created.player.playerId);
  seer.role = 'seer';
  players[1].role = 'wolf';
  players[2].role = 'doctor';
  for (const player of players.slice(3)) player.role = 'villager';
  room.phase = 'night';

  assert.deepEqual(game.act(room.code, seer.id, { targetId: players[1].id }), {
    accepted: true,
  });
  assert.throws(
    () => game.act(room.code, seer.id, { targetId: players[3].id }),
    /already checked/i,
  );
});

test('room sizes are restricted and full rooms reject another player', (t) => {
  const game = new WerewolfGame();
  t.after(() => game.destroy());
  for (const capacity of [6, 9, 12]) assert.equal(game.validateSettings({ capacity }).capacity, capacity);
  assert.throws(() => game.validateSettings({ capacity: 8 }), /6, 9, or 12/);
  const configured = game.validateSettings({ capacity: 9, roles: { wolves: 1, seer: false, witch: true } });
  assert.equal(configured.roles.wolves, 1);
  assert.equal(configured.roles.seer, false);
  assert.equal(configured.roles.witch, true);
  assert.throws(() => game.validateSettings({ capacity: 6, roles: { witch: true } }), /9 or more/i);
  const created = game.createRoom({ socketId: 'socket-0', name: 'Player 0', capacity: 6 });
  for (let index = 1; index < 6; index += 1) {
    game.joinRoom({ socketId: `socket-${index}`, name: `Player ${index}`, code: created.room.code });
  }
  assert.equal(game.requireRoom(created.room.code).players.size, 6);
  assert.throws(() => game.joinRoom({ socketId: 'extra', name: 'Extra', code: created.room.code }), /full/i);
});

test('graceful leave frees the seat, transfers the host, and broadcasts a snapshot', (t) => {
  const game = new WerewolfGame();
  t.after(() => game.destroy());
  const created = game.createRoom({ socketId: 'host-socket', name: 'Host' });
  const guest = game.joinRoom({ socketId: 'guest-socket', name: 'Guest', code: created.room.code });
  const events = [];
  game.on('room', (event) => events.push(event));
  const result = game.leaveRoom(created.room.code, created.player.playerId);
  assert.equal(result.left, true);
  assert.equal(result.disposed, false);
  assert.equal(result.snapshot.players.length, 1);
  assert.equal(result.snapshot.hostId, guest.player.playerId);
  assert.ok(events.some((event) => event.event === 'room:snapshot' && event.data.hostId === guest.player.playerId));
});

test('graceful leave disposes empty and bot-only rooms', (t) => {
  const game = new WerewolfGame();
  t.after(() => game.destroy());
  const created = game.createRoom({ socketId: 'host-socket', name: 'Host' });
  game.addBots(game.requireRoom(created.room.code), 1);
  const result = game.leaveRoom(created.room.code, created.player.playerId);
  assert.equal(result.disposed, true);
  assert.equal(game.rooms.has(created.room.code), false);
});

test('leaving during a game updates the win condition', (t) => {
  const game = new WerewolfGame();
  t.after(() => game.destroy());
  const created = game.createRoom({ socketId: 'host-socket', name: 'Host' });
  const players = [created.player];
  for (let index = 1; index < 6; index += 1) {
    players.push(game.joinRoom({ socketId: `socket-${index}`, name: `Player ${index}`, code: created.room.code }).player);
  }
  const room = game.requireRoom(created.room.code);
  room.phase = 'discussion';
  [...room.players.values()].forEach((player, index) => { player.role = index === 0 ? 'wolf' : 'villager'; });
  const ended = [];
  game.on('room', (event) => { if (event.event === 'game:ended') ended.push(event.data); });
  game.leaveRoom(room.code, created.player.playerId);
  assert.equal(room.phase, 'ended');
  assert.equal(ended[0].winner, 'village');
});
