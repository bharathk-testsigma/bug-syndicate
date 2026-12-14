import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/client.dart';
import 'app.dart';
import 'core/session.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final api = Api(prefs);
  final session = Session(api, prefs);
  final toaster = Toaster();
  runApp(BugSyndicateApp(api: api, session: session, toaster: toaster));
  await session.init();
}
