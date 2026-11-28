import 'package:material_ui/material_ui.dart';

import 'head/head_controller.dart';
import 'services/settings_store.dart';
import 'state/chat_controller.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsStore.load();
  final head = HeadController();
  final chat = ChatController(settings: settings, head: head);
  runApp(PsycheExplorerApp(settings: settings, chat: chat, head: head));
}

class PsycheExplorerApp extends StatelessWidget {
  const PsycheExplorerApp({
    super.key,
    required this.settings,
    required this.chat,
    required this.head,
  });

  final SettingsStore settings;
  final ChatController chat;
  final HeadController head;

  static final _theme = buildTheme();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PsycheExplorer',
      debugShowCheckedModeBanner: false,
      theme: _theme,
      darkTheme: _theme,
      themeMode: ThemeMode.dark,
      home: HomeScreen(settings: settings, chat: chat, head: head),
    );
  }
}
