import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/services/supabase_client.dart';
import 'core/services/user_manager.dart';
import 'routes/app_routes.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseManager.initialize();

  final session = SupabaseManager.client.auth.currentSession;
  final userManager = UserManager();
  userManager.setUser(session?.user);

  runApp(
    ChangeNotifierProvider(
      create: (_) => userManager,
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crossing Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red.shade900),
        scaffoldBackgroundColor: Colors.white,
        cardTheme: CardTheme(
          elevation: 4,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          color: Colors.white,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      initialRoute: AppRoutes.table,
      routes: AppRoutes.routes,
    );
  }
}