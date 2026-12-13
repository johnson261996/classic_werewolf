import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:classic_werewolf/models/game_models.dart';
import 'package:classic_werewolf/screens/game_screen.dart';
import 'package:classic_werewolf/services/solo_game_controller.dart';
import 'package:classic_werewolf/theme/app_theme.dart';

void main() {
  testWidgets('solo game reveals the secret role and sends chat', (
    tester,
  ) async {
    final controller = SoloGameController(
      playerName: 'Nash',
      settings: const RoomSettings(playerCount: 6),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: GameScreen.solo(controller: controller),
      ),
    );

    expect(find.text('Your role is secret'), findsOneWidget);
    await tester.tap(find.text('Tap to reveal'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text(controller.myRole.label), findsOneWidget);
    await tester.tap(find.text('I’m ready'));
    await tester.pump();

    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Night 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));

    await tester.enterText(find.byType(TextField), 'I have a theory.');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.textContaining('I have a theory.'), findsOneWidget);
  });

  test('room sizes create the expected number of role cards', () {
    final six = SoloGameController(
      playerName: 'Nash',
      settings: const RoomSettings(playerCount: 6),
    );
    final nine = SoloGameController(
      playerName: 'Nash',
      settings: const RoomSettings(playerCount: 9, includeWitch: true),
    );

    expect(six.players, hasLength(6));
    expect(nine.players, hasLength(9));
    expect(
      nine.players.where((player) => player.role == PlayerRole.witch),
      hasLength(1),
    );
    six.dispose();
    nine.dispose();
  });
}
