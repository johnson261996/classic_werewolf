import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/home_screen.dart';
import 'services/socket_game_client.dart';
import 'theme/app_theme.dart';

void main() => runApp(const WerewolfApp());

class WerewolfApp extends StatelessWidget {
  const WerewolfApp({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => SocketGameClient(),
    child: MaterialApp(
      title: 'Moonfall',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const HomeScreen(),
    ),
  );
}
