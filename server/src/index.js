'use strict';

require('dotenv').config();
const http = require('node:http');
const express = require('express');
const { Server } = require('socket.io');
const { WerewolfGame } = require('./game');
const { createFirestorePersistence } = require('./persistence');

function attachSocketHandlers(io, game) {
  game.on('room', ({ code, event, data }) => io.to(code).emit(event, data));
  game.on('private', ({ socketId, event, data }) => io.to(socketId).emit(event, data));
  game.on('persistence:error', (error) => console.warn(`Firestore summary write failed: ${error.message}`));

  io.on('connection', (socket) => {
    function sendSnapshot(snapshot) {
      socket.emit('room:snapshot', snapshot);
      if (snapshot.phase === 'lobby') socket.emit('lobby:updated', snapshot);
    }

    function fail(error, ack) {
      const body = { message: error.message || 'Request failed.' };
      socket.emit('game:error', { roomCode: socket.data.roomCode || null, ...body });
      if (typeof ack === 'function') ack({ ok: false, error: body.message });
    }
    function succeed(value, ack) {
      if (typeof ack === 'function') ack({ ok: true, ...value });
    }
    function requireFreshSocket() {
      if (socket.data.playerId) throw new Error('Socket already belongs to a room.');
    }
    function withRoom(payload, ack, operation) {
      try {
        if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw new Error('Payload must be a JSON map.');
        const roomCode = typeof payload.roomCode === 'string' ? payload.roomCode.toUpperCase() : '';
        if (!roomCode) throw new Error('roomCode is required.');
        const result = operation(roomCode, payload);
        succeed(result || {}, ack);
      } catch (error) {
        fail(error, ack);
      }
    }

    socket.on('room:create', (payload, ack) => {
      try {
        if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw new Error('Payload must be a JSON map.');
        requireFreshSocket();
        const result = game.createRoom({ ...payload, socketId: socket.id });
        socket.data.roomCode = result.room.code;
        socket.data.playerId = result.player.playerId;
        socket.join(result.room.code);
        sendSnapshot(result.room);
        succeed({ roomCode: result.room.code, playerId: result.player.playerId, rejoinToken: result.player.rejoinToken, snapshot: result.room }, ack);
      } catch (error) { fail(error, ack); }
    });

    socket.on('room:join', (payload, ack) => {
      try {
        if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw new Error('Payload must be a JSON map.');
        requireFreshSocket();
        const result = game.joinRoom({ ...payload, code: payload.roomCode || payload.code, socketId: socket.id });
        socket.data.roomCode = result.room.code;
        socket.data.playerId = result.player.playerId;
        socket.join(result.room.code);
        sendSnapshot(result.room);
        succeed({ roomCode: result.room.code, playerId: result.player.playerId, rejoinToken: result.player.rejoinToken, snapshot: result.room }, ack);
      } catch (error) { fail(error, ack); }
    });

    socket.on('room:quickMatch', (payload, ack) => {
      try {
        if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw new Error('Payload must be a JSON map.');
        requireFreshSocket();
        const result = game.quickMatch({ ...payload, socketId: socket.id });
        socket.data.roomCode = result.room.code;
        socket.data.playerId = result.player.playerId;
        socket.join(result.room.code);
        sendSnapshot(result.room);
        succeed({ roomCode: result.room.code, playerId: result.player.playerId, rejoinToken: result.player.rejoinToken, snapshot: result.room }, ack);
      } catch (error) { fail(error, ack); }
    });

    socket.on('room:rejoin', (payload, ack) => {
      try {
        if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw new Error('Payload must be a JSON map.');
        const result = game.rejoin({ code: payload.roomCode, token: payload.rejoinToken, socketId: socket.id });
        socket.data.roomCode = result.room.code;
        socket.data.playerId = result.player.playerId;
        socket.join(result.room.code);
        sendSnapshot(result.room);
        succeed({ roomCode: result.room.code, playerId: result.player.playerId, snapshot: result.room }, ack);
      } catch (error) { fail(error, ack); }
    });

    socket.on('room:leave', (payload, ack) => withRoom(payload, ack, (code) => {
      if (socket.data.roomCode !== code) throw new Error('Socket is not in this room.');
      const result = game.leaveRoom(code, socket.data.playerId);
      socket.leave(code);
      delete socket.data.roomCode;
      delete socket.data.playerId;
      return result;
    }));

    socket.on('lobby:settings', (payload, ack) => withRoom(payload, ack, (code, body) => ({
      snapshot: game.updateSettings(code, socket.data.playerId, body.settings || {}),
    })));

    socket.on('lobby:addBots', (payload, ack) => withRoom(payload, ack, (code, body) => {
      const room = game.requireRoom(code);
      game.requireHost(room, socket.data.playerId);
      game.addBots(room, body.count);
      return { snapshot: game.publicRoom(room) };
    }));

    socket.on('game:start', (payload, ack) => withRoom(payload, ack, (code, body) => ({
      snapshot: game.startGame(code, socket.data.playerId, { bots: body.bots || 0 }),
    })));

    socket.on('game:action', (payload, ack) => withRoom(payload, ack, (code, body) => {
      const { roomCode: ignoredRoomCode, ...action } = body;
      const result = game.act(code, socket.data.playerId, action);
      socket.emit('game:actionResult', { roomCode: code, kind: 'accepted', ...result });
      return result;
    }));

    socket.on('chat:send', (payload, ack) => withRoom(payload, ack, (code, body) => {
      const result = game.chat(code, socket.data.playerId, body.message, body.channel || 'public');
      return result;
    }));

    socket.on('game:discussion', (payload, ack) => withRoom(payload, ack, (code) => {
      game.beginDiscussion(code, socket.data.playerId);
      return {};
    }));

    socket.on('disconnect', () => {
      if (socket.data.roomCode && socket.data.playerId) game.disconnect(socket.data.roomCode, socket.data.playerId);
    });
  });
}

async function main() {
  const app = express();
  app.get('/health', (_req, res) => res.json({ ok: true }));
  const server = http.createServer(app);
  const origin = process.env.CLIENT_ORIGIN || '*';
  const io = new Server(server, { cors: { origin: origin === '*' ? '*' : origin.split(',').map((item) => item.trim()), methods: ['GET', 'POST'] } });
  const persistence = await createFirestorePersistence();
  const game = new WerewolfGame({ persistence });
  attachSocketHandlers(io, game);
  const port = Number(process.env.PORT) || 3000;
  server.listen(port, () => console.log(`Werewolf server listening on port ${port}`));

  const shutdown = () => {
    game.destroy();
    io.close(() => server.close());
  };
  process.once('SIGINT', shutdown);
  process.once('SIGTERM', shutdown);
}

if (require.main === module) main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

module.exports = { attachSocketHandlers };
