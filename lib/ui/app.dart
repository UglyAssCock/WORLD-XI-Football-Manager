import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_controller.dart';
import 'screens/game_shell.dart';
import 'screens/start_screen.dart';
import 'screens/tutorial_screen.dart';
import 'theme.dart';

/// Gives every widget access to the [AppController].
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({super.key, required AppController controller, required super.child})
      : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class WorldXIApp extends StatelessWidget {
  final AppController controller;
  const WorldXIApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final seed = accentColors[controller.accent.clamp(0, accentColors.length - 1)];
          return MaterialApp(
            title: 'World XI Football Manager',
            debugShowCheckedModeBanner: false,
            themeMode: controller.themeMode,
            theme: AppTheme.build(seed, Brightness.light),
            darkTheme: AppTheme.build(seed, Brightness.dark),
            home: const RootGate(),
            builder: (context, child) => Stack(children: [
              child!,
              if (controller.busy) const BusyOverlay(),
            ]),
          );
        },
      ),
    );
  }
}

/// First launch shows the tutorial; afterwards the start screen or the game.
class RootGate extends StatelessWidget {
  const RootGate({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    Widget body;
    if (!app.tutorialSeen) {
      body = TutorialScreen(onDone: () => app.setTutorialSeen(true));
    } else if (app.hasGame) {
      body = const GameShell();
    } else {
      body = const StartScreen();
    }
    return ExitGuard(child: body);
  }
}

/// Wraps the main screen: the system back gesture asks before leaving the app.
class ExitGuard extends StatelessWidget {
  final Widget child;
  const ExitGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final exit = await showDialog<bool>(
          context: context,
          builder: (c) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('هل تريد الخروج من التطبيق؟'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('البقاء')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('خروج')),
              ],
            ),
          ),
        );
        if (exit == true) {
          final app = AppScope.read(context);
          if (app.hasGame && app.game!.settings.autosave) {
            try {
              await app.save();
            } catch (_) {}
          }
          await SystemNavigator.pop();
        }
      },
      child: child,
    );
  }
}

class BusyOverlay extends StatelessWidget {
  const BusyOverlay({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: 260,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  app.busyProgress == null
                      ? const CircularProgressIndicator()
                      : LinearProgressIndicator(value: app.busyProgress),
                  const SizedBox(height: 16),
                  Text(app.busyText, textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
