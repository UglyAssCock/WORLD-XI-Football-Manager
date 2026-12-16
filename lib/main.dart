import 'package:material_ui/material_ui.dart';

import 'ui/app.dart';
import 'ui/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController();
  await controller.init();
  runApp(WorldXIApp(controller: controller));
}
