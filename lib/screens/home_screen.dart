import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/game_models.dart';
import '../services/socket_game_client.dart';
import '../services/solo_game_controller.dart';
import '../theme/app_theme.dart';
import 'game_screen.dart';
import 'lobby_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  int _playerCount = 6;
  bool _includeWitch = false;

  RoomSettings get _settings => RoomSettings(
    playerCount: _playerCount,
    includeWitch: _includeWitch,
  );

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _startSolo() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return _showMessage('Choose a nickname first.');
    final game = SoloGameController(playerName: name, settings: _settings);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => GameScreen.solo(controller: game),
      ),
    );
  }

  void _openLobby({String? code, bool quickMatch = false}) {
    final name = _nameController.text.trim();
    if (name.isEmpty) return _showMessage('Choose a nickname first.');
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder:
            (_) => LobbyScreen(
              playerName: name,
              settings: _settings,
              joinCode: code,
              quickMatch: quickMatch,
            ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<SocketGameClient>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: AppTheme.nightIndigo.withValues(alpha: .5),
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.moon,
                          color: AppTheme.nightIndigo,
                          size: 27,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MOONFALL',
                              style: TextStyle(
                                letterSpacing: 3,
                                color: AppTheme.accent,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'A village after dark',
                              style: TextStyle(
                                color: AppTheme.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _ConnectionPill(connected: socket.isConnected),
                    ],
                  ),
                  const SizedBox(height: 27),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF344762), Color(0xFF352E50)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.nightIndigo.withValues(alpha: .12),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.sparkles,
                              color: AppTheme.accent,
                              size: 17,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'PARTY UP · 6–12 PLAYERS',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .72),
                                letterSpacing: 1.4,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Can you spot\nthe wolves?',
                          style: TextStyle(
                            height: 1.02,
                            fontSize: 37,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 11),
                        Text(
                          'Read the room. Trust your friends. Make it to sunrise.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .8),
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 18),
                        const _RoleChips(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _sectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'YOUR PLAYER CARD',
                          style: TextStyle(
                            color: AppTheme.muted,
                            fontSize: 10,
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _nameController,
                          maxLength: 18,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            hintText: 'Choose a nickname',
                            counterText: '',
                            prefixIcon: Icon(LucideIcons.userRound),
                          ),
                        ),
                        const SizedBox(height: 15),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Room size',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DropdownButton<int>(
                              value: _playerCount,
                              borderRadius: BorderRadius.circular(14),
                              items: const [
                                DropdownMenuItem(value: 6, child: Text('6')),
                                DropdownMenuItem(value: 9, child: Text('9')),
                                DropdownMenuItem(value: 12, child: Text('12')),
                              ],
                              onChanged:
                                  (value) => setState(
                                    () => _playerCount = value ?? 6,
                                  ),
                            ),
                            const SizedBox(width: 6),
                            const Text('players'),
                          ],
                        ),
                        if (_playerCount >= 9)
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Add Witch',
                              style: TextStyle(fontSize: 13),
                            ),
                            subtitle: const Text(
                              'Two one-use potions',
                              style: TextStyle(fontSize: 11),
                            ),
                            value: _includeWitch,
                            onChanged:
                                (value) =>
                                    setState(() => _includeWitch = value),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _startSolo,
                    icon: const Icon(LucideIcons.sparkles),
                    label: const Text('Play solo with smart bots'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: AppTheme.accent,
                      foregroundColor: const Color(0xFF25202A),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed:
                              () => _openLobby(quickMatch: true),
                          icon: const Icon(LucideIcons.zap),
                          label: const Text('Quick match'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openLobby(),
                          icon: const Icon(LucideIcons.plus),
                          label: const Text('Private room'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            side: BorderSide(
                              color: AppTheme.dayBlue.withValues(alpha: .5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _sectionCard(
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.keyRound,
                          color: AppTheme.dayBlue,
                          size: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              hintText: 'Enter room code',
                              counterText: '',
                              isDense: true,
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            final code = _codeController.text.trim();
                            if (code.length != 6) {
                              _showMessage('Room codes have 6 characters.');
                              return;
                            }
                            _openLobby(code: code);
                          },
                          child: const Text('JOIN'),
                        ),
                      ],
                    ),
                  ),
                  if (socket.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    _ErrorBanner(message: socket.errorMessage!),
                  ],
                  const SizedBox(height: 12),
                  const Text(
                    'Solo demo runs offline. Online rooms need a running Socket.io server.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .05)),
    ),
    child: child,
  );
}

class _RoleChips extends StatelessWidget {
  const _RoleChips();

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 7,
    runSpacing: 7,
    children: const [
      _RoleChip(icon: LucideIcons.shield, label: 'Guard'),
      _RoleChip(icon: LucideIcons.eye, label: 'Seer'),
      _RoleChip(icon: LucideIcons.sword, label: 'Hunter'),
      _RoleChip(icon: LucideIcons.pawPrint, label: 'Wolf'),
    ],
  );
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .08)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppTheme.accent),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    ),
  );
}

class _ConnectionPill extends StatelessWidget {
  const _ConnectionPill({required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: (connected ? const Color(0xFF52D5A7) : AppTheme.muted).withValues(
        alpha: .12,
      ),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        Icon(
          connected ? LucideIcons.wifi : LucideIcons.wifiOff,
          size: 12,
          color: connected ? const Color(0xFF52D5A7) : AppTheme.muted,
        ),
        const SizedBox(width: 5),
        Text(
          connected ? 'ONLINE' : 'OFFLINE',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: connected ? const Color(0xFF52D5A7) : AppTheme.muted,
          ),
        ),
      ],
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF4A2937),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(message, style: const TextStyle(color: Color(0xFFFFCFD8))),
  );
}
