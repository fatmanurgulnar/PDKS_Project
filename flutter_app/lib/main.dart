
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_page.dart';
import 'login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final Widget startPage = await getStartPage();

  runApp(
    MyApp(
      startPage: startPage,
    ),
  );
}

Future<Widget> getStartPage() async {
  final prefs = await SharedPreferences.getInstance();

  final bool loggedIn = prefs.getBool("loggedIn") ?? false;

  if (!loggedIn) {
    return const LoginPage();
  }

  final String? tckn = prefs.getString("tckn");
  final String? name = prefs.getString("name");
  final String? role = prefs.getString("role");
  final int? userId = prefs.getInt("userId");

  final bool userDataIsValid =
      tckn != null &&
      tckn.isNotEmpty &&
      name != null &&
      name.isNotEmpty &&
      role != null &&
      role.isNotEmpty &&
      userId != null;

  if (!userDataIsValid) {
    await prefs.clear();
    return const LoginPage();
  }

  return DashboardPage(
    tckn: tckn,
    name: name,
    role: role,
    userId: userId,
  );
}

class MyApp extends StatelessWidget {
  final Widget startPage;

  const MyApp({
    super.key,
    required this.startPage,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PDKS',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.blue,
      ),
      home: startPage,
    );
  }
}
