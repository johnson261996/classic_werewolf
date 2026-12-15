'use strict';

const crypto = require('node:crypto');
const EventEmitter = require('node:events');

const ROOM_CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CAPACITIES = new Set([6, 9, 12]);
const DEFAULT_SETTINGS = Object.freeze({
  capacity: 6,
  witchEnabled: false,
  timers: { roleReveal: 5, night: 30, discussion: 45, voting: 30, morning: 8 },
});
const TIMER_LIMITS = {
  roleReveal: [3, 15], night: [10, 180], discussion: [10, 300], voting: [10, 180], morning: [3, 60],
};

function isObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function cleanName(value) {
  return typeof value === 'string' ? value.trim().replace(/\s+/g, ' ').slice(0, 20) : '';
}

function makeRoomCode() {
  let code = '';
  for (let i = 0; i < 6; i += 1) code += ROOM_CODE_CHARS[crypto.randomInt(ROOM_CODE_CHARS.length)];
  return code;
}

function makeRoles(capacity, witchEnabled, roleSettings) {
  const configured = roleSettings || {
    wolves: capacity >= 12 ? 3 : 2,
    seer: true, doctor: true, hunter: true, witch: witchEnabled,
  };
  const roles = Array(configured.wolves).fill('wolf');
  for (const role of ['seer', 'doctor', 'hunter', 'witch']) {
    if (configured[role]) roles.push(role);
  }
  while (roles.length < capacity) roles.push('villager');
  return roles;
}

class WerewolfGame extends EventEmitter {
  constructor(options = {}) {
    super();
    this.rooms = new Map();
    this.randomInt = options.randomInt || crypto.randomInt;
    this.now = options.now || Date.now;
    this.persistence = options.persistence || null;
  }

  createRoom({ socketId, name, capacity, witchEnabled, roles, timers } = {}) {
    const playerName = cleanName(name);
    if (!socketId || !playerName) throw new Error('A socket and player name are required.');
    const settings = this.validateSettings({ capacity, witchEnabled, roles, timers });
    let code = makeRoomCode();
    while (this.rooms.has(code)) code = makeRoomCode();
    const player = this.newPlayer(socketId, playerName);
    const room = {
      code, hostId: player.id, settings, players: new Map([[player.id, player]]),
      phase: 'lobby', round: 0, timer: null, deadline: null, actions: {},
      lastDoctorTarget: null, votes: new Map(), pendingHunter: null,
      createdAt: this.now(), endedAt: null,
    };
    this.rooms.set(code, room);
    return { room: this.publicRoom(room), player: this.playerCredentials(player) };
  }

  validateSettings({ capacity, witchEnabled, timers, roles } = {}) {
    const selectedCapacity = capacity === undefined ? DEFAULT_SETTINGS.capacity : capacity;
    if (!CAPACITIES.has(selectedCapacity)) throw new Error('Capacity must be 6, 9, or 12.');
    if (witchEnabled !== undefined && typeof witchEnabled !== 'boolean') throw new Error('witchEnabled must be a boolean.');
    const roleDefaults = {
      wolves: selectedCapacity >= 12 ? 3 : 2,
      seer: true, doctor: true, hunter: true, witch: witchEnabled === true,
    };
    const selectedRoles = { ...roleDefaults };
    if (roles !== undefined) {
      const requestedRoles = roles;
      if (!isObject(requestedRoles)) throw new Error('Roles must be an object.');
      for (const [role, value] of Object.entries(requestedRoles)) {
        if (!Object.hasOwn(roleDefaults, role)) throw new Error(`Unknown role setting: ${role}.`);
        if (role === 'wolves' ? !Number.isInteger(value) : typeof value !== 'boolean') {
          throw new Error(`Invalid ${role} role setting.`);
        }
        selectedRoles[role] = value;
      }
    }
    const selectedWitch = roles && roles.witch !== undefined ? selectedRoles.witch : witchEnabled === true;
    selectedRoles.witch = selectedWitch;
    if (!Number.isInteger(selectedRoles.wolves) || selectedRoles.wolves < 1 || selectedRoles.wolves >= selectedCapacity / 2) {
      throw new Error('Wolf count must be at least one and below half the room capacity.');
    }
    if (selectedWitch && selectedCapacity < 9) throw new Error('The witch role requires a room of 9 or more players.');
    const specialRoleCount = ['seer', 'doctor', 'hunter', 'witch'].filter((role) => selectedRoles[role]).length;
    if (selectedRoles.wolves + specialRoleCount >= selectedCapacity) throw new Error('Role settings must leave at least one villager seat.');
    const selectedTimers = { ...DEFAULT_SETTINGS.timers };
    if (timers !== undefined) {
      if (!isObject(timers)) throw new Error('Timers must be an object.');
      for (const [phase, value] of Object.entries(timers)) {
        const bounds = TIMER_LIMITS[phase];
        if (!bounds || !Number.isInteger(value) || value < bounds[0] || value > bounds[1]) {
          throw new Error(`Invalid ${phase} timer.`);
        }
        selectedTimers[phase] = value;
      }
    }
    return { capacity: selectedCapacity, witchEnabled: selectedWitch, roles: selectedRoles, timers: selectedTimers };
  }

  newPlayer(socketId, name, bot = false) {
    return {
      id: crypto.randomUUID(), socketId, token: crypto.randomBytes(24).toString('hex'),
      name, bot, connected: !bot, alive: true, role: null, score: 0,
      witchHeal: true, witchPoison: true,
    };
  }

  playerCredentials(player) {
    return { playerId: player.id, rejoinToken: player.token, name: player.name };
  }

  joinRoom({ socketId, name, code } = {}) {
    const room = this.rooms.get(String(code || '').toUpperCase());
    const playerName = cleanName(name);
    if (!room || room.phase !== 'lobby') throw new Error('Room is unavailable.');
    if (!socketId || !playerName) throw new Error('A socket and player name are required.');
    if (room.players.size >= room.settings.capacity) throw new Error('Room is full.');
    const player = this.newPlayer(socketId, playerName);
    room.players.set(player.id, player);
    this.publish(room);
    return { room: this.publicRoom(room), player: this.playerCredentials(player) };
  }

  quickMatch({ socketId, name, capacity, witchEnabled, roles, timers } = {}) {
    const room = [...this.rooms.values()].find((candidate) =>
      candidate.phase === 'lobby' && candidate.players.size < candidate.settings.capacity &&
      (capacity === undefined || candidate.settings.capacity === capacity));
    if (!room) return this.createRoom({ socketId, name, capacity, witchEnabled, roles, timers });
    return this.joinRoom({ socketId, name, code: room.code });
  }

  addBots(room, count) {
    if (!Number.isInteger(count) || count < 0 || count > room.settings.capacity - room.players.size) {
      throw new Error('Invalid bot seat count.');
    }
    for (let index = 0; index < count; index += 1) {
      const bot = this.newPlayer(`bot:${crypto.randomUUID()}`, `Bot ${room.players.size}`, true);
      room.players.set(bot.id, bot);
    }
    this.publish(room);
  }

  updateSettings(code, playerId, updates) {
    const room = this.requireRoom(code);
    this.requireHost(room, playerId);
    if (room.phase !== 'lobby') throw new Error('Settings can only change in the lobby.');
    if (!isObject(updates)) throw new Error('Settings must be an object.');
    const changedCapacity = updates.capacity !== undefined && updates.capacity !== room.settings.capacity;
    let updatedRoles = updates.roles ? { ...room.settings.roles, ...updates.roles } : undefined;
    if (!updatedRoles && changedCapacity) updatedRoles = undefined;
    else if (!updatedRoles && updates.witchEnabled !== undefined) {
      updatedRoles = { ...room.settings.roles, witch: updates.witchEnabled };
    } else if (!updatedRoles) updatedRoles = room.settings.roles;
    const settings = this.validateSettings({
      ...room.settings, ...updates,
      roles: updatedRoles,
      timers: updates.timers || room.settings.timers,
    });
    if (room.players.size > settings.capacity) throw new Error('Remove players before lowering capacity.');
    room.settings = settings;
    this.publish(room);
    return this.publicRoom(room);
  }

  startGame(code, playerId, { bots = 0 } = {}) {
    const room = this.requireRoom(code);
    this.requireHost(room, playerId);
    if (room.phase !== 'lobby') throw new Error('Game has already started.');
    if (!Number.isInteger(bots) || bots < 0) throw new Error('Bot count must be a non-negative integer.');
    if (bots > 0) this.addBots(room, bots);
    if (room.players.size !== room.settings.capacity) throw new Error('Fill all seats before starting.');
    room.phase = 'roleReveal';
    room.round = 1;
    const players = [...room.players.values()];
    const roles = makeRoles(room.settings.capacity, room.settings.witchEnabled, room.settings.roles);
    for (let i = roles.length - 1; i > 0; i -= 1) {
      const j = this.randomInt(i + 1);
      [roles[i], roles[j]] = [roles[j], roles[i]];
    }
    players.forEach((player, index) => {
      player.role = roles[index];
      this.sendPrivate(player, 'game:role', {
        role: player.role, round: room.round,
        witchHealAvailable: player.witchHeal, witchPoisonAvailable: player.witchPoison,
      });
    });
    this.publish(room);
    this.schedulePhase(room, room.settings.timers.roleReveal, () => {
      room.phase = 'night';
      this.publish(room);
      this.schedulePhase(room);
      this.scheduleBots(room);
    });
    return this.publicRoom(room);
  }

  act(code, playerId, payload) {
    const room = this.requireRoom(code);
    const player = room.players.get(playerId);
    const canUseHunterShot = room.phase === 'hunter' && room.pendingHunter === playerId;
    if (!player || player.bot || !player.connected || (!player.alive && !canUseHunterShot)) throw new Error('Player cannot act.');
    if (!isObject(payload)) throw new Error('Action payload must be an object.');
    const target = payload.targetId;
    const targetPlayer = target && room.players.get(target);
    if (room.phase === 'night') {
      if (['wolf', 'seer', 'doctor'].includes(player.role)) {
        if (!targetPlayer || !targetPlayer.alive || (targetPlayer.id === player.id && player.role !== 'doctor')) throw new Error('Invalid target.');
        if (player.role === 'wolf' && targetPlayer.role === 'wolf') throw new Error('Wolves cannot target a wolf.');
        if (player.role === 'seer' && room.actions.seer) throw new Error('The Seer has already checked a player this night.');
        if (player.role === 'doctor' && target === room.lastDoctorTarget) throw new Error('Doctor must protect a different target this night.');
        if (player.role === 'wolf') room.actions.wolf = room.actions.wolf || new Map();
        if (player.role === 'wolf') room.actions.wolf.set(player.id, target);
        if (player.role === 'wolf') this.publishWolfVote(room);
        if (player.role === 'seer') {
          room.actions.seer = target;
          player.score += targetPlayer.role === 'wolf' ? 2 : 1;
          this.sendPrivate(player, 'game:actionResult', { kind: 'investigation', targetId: target, name: targetPlayer.name, faction: targetPlayer.role === 'wolf' ? 'wolf' : 'village' });
        }
        if (player.role === 'doctor') {
          room.actions.doctor = target;
          this.sendPrivate(player, 'game:actionResult', {
            kind: 'doctorProtection',
            targetId: targetPlayer.id,
            name: targetPlayer.name,
          });
        }
        this.maybeResolveNight(room);
        return { accepted: true };
      }
      if (player.role === 'witch') {
        const hasHeal = payload.heal === undefined || typeof payload.heal === 'boolean';
        const hasPoison = payload.poisonTargetId === undefined || typeof payload.poisonTargetId === 'string';
        if (!hasHeal || !hasPoison || (payload.heal !== true && !payload.poisonTargetId)) throw new Error('Choose a valid witch potion action.');
        if (payload.heal === true && !player.witchHeal) throw new Error('Healing potion already used.');
        const poisonTarget = payload.poisonTargetId && room.players.get(payload.poisonTargetId);
        if (payload.poisonTargetId && (!player.witchPoison || !poisonTarget || !poisonTarget.alive || poisonTarget.id === player.id)) {
          throw new Error('Invalid poison target or potion already used.');
        }
        room.actions.witch = room.actions.witch || {};
        room.actions.witch.playerId = player.id;
        if (payload.heal === true) {
          player.witchHeal = false;
          room.actions.witch.heal = true;
        }
        if (poisonTarget) {
          player.witchPoison = false;
          room.actions.witch.poisonTarget = poisonTarget.id;
        }
        this.maybeResolveNight(room);
        return {
          accepted: true,
          witchHealAvailable: player.witchHeal,
          witchPoisonAvailable: player.witchPoison,
        };
      }
      throw new Error('No night action is available to this role.');
    }
    if (room.phase === 'voting') {
      if (payload.skip !== true && (!targetPlayer || !targetPlayer.alive || targetPlayer.id === player.id)) throw new Error('Invalid vote target.');
      room.votes.set(player.id, payload.skip === true ? 'skip' : target);
      this.maybeResolveVote(room);
      if (room.phase === 'voting') this.publish(room);
      return { accepted: true };
    }
    if (room.phase === 'hunter' && room.pendingHunter === player.id) {
      if (payload.skip !== true && (!targetPlayer || !targetPlayer.alive || targetPlayer.id === player.id)) throw new Error('Invalid hunter target.');
      this.clearTimer(room);
      const victim = payload.skip === true ? null : targetPlayer;
      room.pendingHunter = null;
      this.finishEliminations(room, victim ? [victim] : []);
      return { accepted: true };
    }
    throw new Error('Action is not valid in this phase.');
  }

  chat(code, playerId, message, channel = 'public') {
    const room = this.requireRoom(code);
    const player = room.players.get(playerId);
    if (!player || player.bot || !player.connected) throw new Error('Player is not connected.');
    if (typeof message !== 'string' || !message.trim() || message.length > 500) throw new Error('Message must be 1–500 characters.');
    if (!['public', 'wolves', 'ghosts'].includes(channel)) throw new Error('Invalid chat channel.');
    if (channel === 'public' && (!player.alive || !['lobby', 'morning', 'discussion', 'voting'].includes(room.phase))) {
      throw new Error('Public chat is unavailable now.');
    }
    if (channel === 'wolves' && (!player.alive || player.role !== 'wolf' || !['night', 'discussion'].includes(room.phase))) {
      throw new Error('Wolf chat is unavailable to this player.');
    }
    if (channel === 'ghosts' && (player.alive || room.phase === 'ended')) throw new Error('Ghost chat is unavailable to this player.');
    const event = { channel, playerId, name: player.name, message: message.trim().slice(0, 500), sentAt: this.now() };
    if (channel === 'public') this.emitToRoom(room, 'chat:message', event);
    else if (channel === 'wolves') {
      for (const member of room.players.values()) if (member.alive && member.role === 'wolf') this.sendPrivate(member, 'chat:message', event);
    } else {
      for (const member of room.players.values()) if (!member.alive) this.sendPrivate(member, 'chat:message', event);
    }
    return { accepted: true };
  }

  beginDiscussion(code, playerId) {
    const room = this.requireRoom(code);
    this.requireHost(room, playerId);
    if (room.phase !== 'morning') throw new Error('Discussion can only start after morning.');
    this.openDiscussion(room);
  }

  openDiscussion(room) {
    room.phase = 'discussion';
    this.publish(room);
    this.schedulePhase(room, room.settings.timers.discussion, () => this.beginVoting(room));
  }

  disconnect(code, playerId) {
    const room = this.rooms.get(String(code || '').toUpperCase());
    const player = room && room.players.get(playerId);
    if (!player || player.bot) return;
    player.connected = false;
    player.socketId = null;
    this.publish(room);
    player.disconnectTimer = setTimeout(() => {
      if (!player.connected && room.players.has(player.id) && room.phase === 'lobby') {
        this.removePlayer(room.code, player.id);
      } else if (!player.connected && room.players.has(player.id) && room.phase !== 'ended') {
        player.alive = false;
        this.emitToRoom(room, 'player:left', { kind: 'disconnect', playerId: player.id });
        this.processEliminations(room, [player], 'disconnect');
      }
    }, 60_000);
    if (player.disconnectTimer.unref) player.disconnectTimer.unref();
  }

  rejoin({ code, token, socketId } = {}) {
    const room = this.requireRoom(code);
    const player = [...room.players.values()].find((member) => member.token === token);
    if (!player || player.bot || player.connected || !socketId) throw new Error('Rejoin credentials are invalid or expired.');
    if (player.disconnectTimer) clearTimeout(player.disconnectTimer);
    player.disconnectTimer = null;
    player.connected = true;
    player.socketId = socketId;
    this.sendPrivate(player, 'game:role', {
      role: player.role, round: room.round,
      witchHealAvailable: player.witchHeal, witchPoisonAvailable: player.witchPoison,
    });
    this.publish(room);
    return { room: this.publicRoom(room), player: this.playerCredentials(player) };
  }

  removePlayer(code, playerId) {
    const room = this.rooms.get(String(code || '').toUpperCase());
    const player = room && room.players.get(playerId);
    if (!player || room.phase !== 'lobby') return;
    room.players.delete(playerId);
    if (player.disconnectTimer) clearTimeout(player.disconnectTimer);
    if (room.hostId === playerId) {
      const next = [...room.players.values()].find((member) => !member.bot);
      room.hostId = next ? next.id : null;
    }
    if (![...room.players.values()].some((member) => !member.bot)) {
      this.clearTimer(room);
      this.rooms.delete(room.code);
    }
    else this.publish(room);
  }

  leaveRoom(code, playerId) {
    const room = this.requireRoom(code);
    const player = room.players.get(playerId);
    if (!player || player.bot) throw new Error('Player is not in this room.');
    if (player.disconnectTimer) clearTimeout(player.disconnectTimer);

    if (player.role === 'wolf' && room.actions.wolf) room.actions.wolf.delete(player.id);
    if (player.role === 'seer') delete room.actions.seer;
    if (player.role === 'doctor') delete room.actions.doctor;
    if (room.actions.witch && room.actions.witch.playerId === player.id) delete room.actions.witch;
    room.votes.delete(player.id);
    for (const [voterId, targetId] of room.votes) if (targetId === player.id) room.votes.set(voterId, 'skip');
    const wasPendingHunter = room.pendingHunter === player.id;
    room.players.delete(player.id);
    this.emitToRoom(room, 'player:left', { kind: 'leave', playerId: player.id, name: player.name });

    const nextHost = [...room.players.values()].find((member) => !member.bot && member.connected) ||
      [...room.players.values()].find((member) => !member.bot);
    if (room.hostId === player.id) room.hostId = nextHost ? nextHost.id : null;

    const hasHuman = [...room.players.values()].some((member) => !member.bot);
    if (!room.players.size || !hasHuman) {
      this.clearTimer(room);
      for (const member of room.players.values()) if (member.disconnectTimer) clearTimeout(member.disconnectTimer);
      this.rooms.delete(room.code);
      return { roomCode: room.code, left: true, disposed: true };
    }

    if (wasPendingHunter) {
      this.clearTimer(room);
      room.pendingHunter = null;
      this.finishEliminations(room, []);
    } else if (room.phase !== 'lobby' && room.phase !== 'ended') {
      const winner = this.getWinner(room);
      if (winner) this.endGame(room, winner);
      else if (room.phase === 'night') this.maybeResolveNight(room);
      else if (room.phase === 'voting') this.maybeResolveVote(room);
    }
    if (this.rooms.has(room.code)) this.publish(room);
    return { roomCode: room.code, left: true, disposed: false, snapshot: this.publicRoom(room) };
  }

  requireRoom(code) {
    const room = this.rooms.get(String(code || '').toUpperCase());
    if (!room) throw new Error('Room not found.');
    return room;
  }

  requireHost(room, playerId) {
    if (room.hostId !== playerId) throw new Error('Only the host can do this.');
  }

  publicRoom(room) {
    const voteCounts = new Map();
    if (room.phase === 'voting') {
      for (const targetId of room.votes.values()) {
        if (targetId !== 'skip') voteCounts.set(targetId, (voteCounts.get(targetId) || 0) + 1);
      }
    }
    return {
      roomCode: room.code, code: room.code, phase: room.phase, round: room.round, hostId: room.hostId,
      settings: structuredClone(room.settings), deadline: room.deadline,
      players: [...room.players.values()].map((player) => ({
        id: player.id, name: player.name, bot: player.bot, connected: player.connected,
        alive: player.alive, host: player.id === room.hostId,
        voteCount: voteCounts.get(player.id) || 0,
        ...(room.phase === 'ended' ? { role: player.role } : {}),
      })),
    };
  }

  publish(room) {
    this.emitToRoom(room, 'room:state', this.publicRoom(room));
  }

  emitToRoom(room, event, data) {
    const names = {
      'room:state': roomPhaseEvents(data),
      'phase:timer': ['game:phase'],
      'player:eliminated': ['game:announce'],
      'player:left': ['game:announce'],
      'morning:result': ['game:announce'],
      'vote:result': ['game:announce'],
      'hunter:window': ['game:announce'],
      'game:ended': ['game:ended'],
      'chat:message': ['chat:message'],
    };
    const outputEvents = names[event] || [event];
    for (const outputEvent of outputEvents) {
      this.emit('room', { code: room.code, event: outputEvent, data: { roomCode: room.code, ...data } });
    }
  }

  sendPrivate(player, event, data) {
    if (player.socketId && !player.bot) {
      this.emit('private', {
        socketId: player.socketId, event,
        data: { roomCode: [...this.rooms.values()].find((room) => room.players.has(player.id))?.code, ...data },
      });
    }
  }

  publishWolfVote(room) {
    const votes = room.actions.wolf || new Map();
    const counts = new Map();
    for (const targetId of votes.values()) {
      counts.set(targetId, (counts.get(targetId) || 0) + 1);
    }
    const tally = {
      kind: 'wolfVotes',
      votesCast: votes.size,
      votesNeeded: [...room.players.values()].filter(
        (player) => player.alive && player.role === 'wolf',
      ).length,
      targets: [...counts.entries()].map(([targetId, count]) => ({
        targetId,
        count,
      })),
    };
    for (const wolf of room.players.values()) {
      if (wolf.alive && wolf.role === 'wolf') {
        this.sendPrivate(wolf, 'game:actionResult', tally);
      }
    }
  }

  schedulePhase(room, seconds, callback) {
    this.clearTimer(room);
    const duration = seconds || room.settings.timers[room.phase] || 1;
    room.deadline = this.now() + duration * 1000;
    if (room.phase === 'night') this.publishWolfVote(room);
    this.emitToRoom(room, 'phase:timer', { phase: room.phase, round: room.round, deadline: room.deadline, duration });
    room.timer = setTimeout(() => {
      room.timer = null;
      room.deadline = null;
      if (callback) callback();
      else if (room.phase === 'night') this.resolveNight(room);
      else if (room.phase === 'discussion') this.beginVoting(room);
      else if (room.phase === 'voting') this.resolveVote(room);
      else if (room.phase === 'morning') this.openDiscussion(room);
      this.publish(room);
    }, duration * 1000);
    if (room.timer.unref) room.timer.unref();
  }

  clearTimer(room) {
    if (room.timer) clearTimeout(room.timer);
    room.timer = null;
    room.deadline = null;
  }

  scheduleBots(room) {
    const delay = 150 + this.randomInt(650);
    const timer = setTimeout(() => {
      if (room.phase === 'night') {
        const wolves = [...room.players.values()].filter((p) => p.bot && p.alive && p.role === 'wolf');
        for (const bot of wolves) if (!room.actions.wolf || !room.actions.wolf.has(bot.id)) {
          const target = this.pick(room, (p) => p.alive && p.role !== 'wolf');
          if (target) {
            room.actions.wolf = room.actions.wolf || new Map();
            room.actions.wolf.set(bot.id, target.id);
          }
        }
        for (const bot of room.players.values()) {
          if (!bot.bot || !bot.alive) continue;
          if (bot.role === 'seer' && !room.actions.seer) {
            const target = this.pick(room, (p) => p.alive && p.id !== bot.id);
            if (target) room.actions.seer = target.id;
          }
          if (bot.role === 'doctor' && !room.actions.doctor) {
            const target = this.pick(room, (p) => p.alive && p.id !== room.lastDoctorTarget);
            if (target) room.actions.doctor = target.id;
          }
          if (bot.role === 'witch' && !room.actions.witch) {
            const victimId = room.actions.wolf && [...room.actions.wolf.values()][0];
            const action = { playerId: bot.id };
            if (bot.witchHeal && victimId && this.randomInt(2) === 0) {
              action.heal = true;
              bot.witchHeal = false;
            } else if (bot.witchPoison && this.randomInt(4) === 0) {
              const target = this.pick(room, (p) => p.alive && p.id !== bot.id);
              if (target) {
                action.poisonTarget = target.id;
                bot.witchPoison = false;
              }
            }
            room.actions.witch = action;
          }
        }
        this.publishWolfVote(room);
        this.maybeResolveNight(room);
      } else if (room.phase === 'voting') {
        for (const bot of room.players.values()) {
          if (bot.bot && bot.alive && !room.votes.has(bot.id)) {
            const target = this.pick(room, (p) => p.alive && p.id !== bot.id);
            room.votes.set(bot.id, target ? target.id : 'skip');
          }
        }
        this.maybeResolveVote(room);
        if (room.phase === 'voting') this.publish(room);
      }
    }, delay);
    if (timer.unref) timer.unref();
  }

  pick(room, predicate) {
    const candidates = [...room.players.values()].filter(predicate);
    return candidates.length ? candidates[this.randomInt(candidates.length)] : null;
  }

  maybeResolveNight(room) {
    const required = [...room.players.values()].filter((p) => p.alive);
    const waiting = required.some((p) =>
      (p.role === 'wolf' && !(room.actions.wolf && room.actions.wolf.has(p.id))) ||
      (p.role === 'seer' && !room.actions.seer) ||
      (p.role === 'doctor' && !room.actions.doctor) ||
      (p.role === 'witch' && (!room.actions.witch || room.actions.witch.playerId !== p.id)));
    if (!waiting) this.resolveNight(room);
  }

  resolveNight(room) {
    if (room.phase !== 'night') return;
    this.clearTimer(room);
    const wolfVotes = room.actions.wolf ? [...room.actions.wolf.values()] : [];
    const counts = new Map();
    wolfVotes.forEach((id) => counts.set(id, (counts.get(id) || 0) + 1));
    const victimId = [...counts.entries()].sort((a, b) => b[1] - a[1])[0]?.[0];
    const killed = victimId && victimId !== room.actions.doctor && room.actions.witch?.heal !== true
      ? [room.players.get(victimId)].filter(Boolean) : [];
    const poison = room.actions.witch?.poisonTarget && room.players.get(room.actions.witch.poisonTarget);
    if (poison && poison.alive && !killed.some((p) => p.id === poison.id)) killed.push(poison);
    if (room.actions.doctor) room.lastDoctorTarget = room.actions.doctor;
    room.lastEliminated = [];
    for (const victim of killed) if (victim) victim.alive = false;
    room.actions = {};
    this.processEliminations(room, killed, 'night');
  }

  processEliminations(room, victims, source) {
    const living = victims.filter((player) => player && !player._processed);
    for (const player of living) {
      player._processed = true;
      player.alive = false;
      if (source === 'night' || source === 'hunter') {
        room.lastEliminated = room.lastEliminated || [];
        if (!room.lastEliminated.includes(player.id)) room.lastEliminated.push(player.id);
      }
      this.emitToRoom(room, 'player:eliminated', { playerId: player.id, name: player.name, source });
    }
    const hunter = living.find((player) => player.role === 'hunter');
    if (hunter && source !== 'disconnect') {
      room.pendingHunter = hunter.id;
      room.phase = 'hunter';
      this.publish(room);
      this.emitToRoom(room, 'hunter:window', { playerId: hunter.id, seconds: 10 });
      this.sendPrivate(hunter, 'game:actionResult', { kind: 'hunter', targets: [...room.players.values()].filter((p) => p.alive).map((p) => ({ id: p.id, name: p.name })) });
      this.schedulePhase(room, 10, () => {
        room.pendingHunter = null;
        this.finishEliminations(room, []);
      });
      return;
    }
    if (source === 'disconnect') {
      const outcome = this.getWinner(room);
      if (outcome) this.endGame(room, outcome);
      else this.publish(room);
      return;
    }
    this.finishEliminations(room, []);
  }

  finishEliminations(room, chainedVictims) {
    if (chainedVictims.length) {
      this.processEliminations(room, chainedVictims, 'hunter');
      return;
    }
    const outcome = this.getWinner(room);
    if (outcome) return this.endGame(room, outcome);
    if (room.phase === 'hunter' || room.phase === 'night') {
      room.phase = 'morning';
      this.publish(room);
      this.emitToRoom(room, 'morning:result', {
        eliminated: (room.lastEliminated || []).map((id) => room.players.get(id)).filter(Boolean).map((p) => ({ id: p.id, name: p.name })),
        round: room.round,
      });
      this.schedulePhase(room, room.settings.timers.morning);
    } else {
      room.round += 1;
      room.phase = 'night';
      room.votes.clear();
      room.actions = {};
      room.lastEliminated = [];
      this.publish(room);
      this.schedulePhase(room);
      this.scheduleBots(room);
    }
  }

  beginVoting(room) {
    if (room.phase !== 'discussion') return;
    room.phase = 'voting';
    room.votes.clear();
    this.publish(room);
    this.schedulePhase(room, room.settings.timers.voting);
    this.scheduleBots(room);
  }

  maybeResolveVote(room) {
    const livingCount = [...room.players.values()].filter((p) => p.alive).length;
    if (room.votes.size >= livingCount) this.resolveVote(room);
  }

  resolveVote(room) {
    if (room.phase !== 'voting') return;
    this.clearTimer(room);
    const counts = new Map();
    for (const vote of room.votes.values()) counts.set(vote, (counts.get(vote) || 0) + 1);
    const ranked = [...counts.entries()].filter(([id]) => id !== 'skip').sort((a, b) => b[1] - a[1]);
    let eliminated = [];
    const skipCount = counts.get('skip') || 0;
    const tied = ranked.length > 1 && ranked[0][1] === ranked[1][1] ||
      ranked.length > 0 && skipCount === ranked[0][1];
    if (ranked.length && (!ranked[1] || ranked[0][1] > ranked[1][1]) && skipCount < ranked[0][1]) {
      const target = room.players.get(ranked[0][0]);
      if (target && target.alive) eliminated = [target];
    }
    this.emitToRoom(room, 'vote:result', {
      counts: Object.fromEntries(counts), eliminated: eliminated.map((p) => p.id), tied,
    });
    this.processEliminations(room, eliminated, 'vote');
  }

  getWinner(room) {
    const alive = [...room.players.values()].filter((player) => player.alive);
    const wolves = alive.filter((player) => player.role === 'wolf').length;
    if (wolves === 0) return 'village';
    if (wolves >= alive.length - wolves) return 'wolves';
    return null;
  }

  endGame(room, winner) {
    this.clearTimer(room);
    room.phase = 'ended';
    room.endedAt = this.now();
    const ranked = [...room.players.values()].sort((a, b) => b.score - a.score);
    const summary = {
      code: room.code, winner, round: room.round, endedAt: room.endedAt,
      mvp: ranked[0] ? { playerId: ranked[0].id, name: ranked[0].name } : null,
      players: [...room.players.values()].map((p) => ({ playerId: p.id, name: p.name, role: p.role, alive: p.alive, bot: p.bot })),
    };
    this.emitToRoom(room, 'game:ended', summary);
    this.publish(room);
    if (this.persistence) {
      const safeSummary = {
        code: summary.code, winner: summary.winner, round: summary.round, endedAt: summary.endedAt,
        mvp: summary.mvp, playerCount: summary.players.length,
      };
      Promise.resolve(this.persistence.saveSummary(safeSummary)).catch((error) => this.emit('persistence:error', error));
    }
    setTimeout(() => {
      if (this.rooms.get(room.code) === room) this.rooms.delete(room.code);
    }, 10 * 60 * 1000).unref?.();
  }

  destroy() {
    for (const room of this.rooms.values()) {
      this.clearTimer(room);
      for (const player of room.players.values()) if (player.disconnectTimer) clearTimeout(player.disconnectTimer);
    }
    this.rooms.clear();
  }
}

function roomPhaseEvents(data) {
  return data.phase === 'lobby' ? ['room:snapshot', 'lobby:updated'] : ['room:snapshot'];
}

module.exports = { WerewolfGame, makeRoles, CAPACITIES };
