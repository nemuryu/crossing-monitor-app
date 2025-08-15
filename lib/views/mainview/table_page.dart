import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/supabase_client.dart';
import '../../core/services/user_manager.dart';
import '../login/login_page.dart';
import '../../routes/app_routes.dart';
import 'data_table_rows.dart';

class TablePage extends StatelessWidget {
  const TablePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserManager>().user;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text("Home"),
        actions: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(child: Text(user.email ?? '')),
            ),
          IconButton(
            icon: const Icon(Icons.bar_chart_outlined),
            onPressed: () {
              Navigator.pushNamed(context, AppRoutes.statistics);
            },
          ),
          IconButton(
            icon: const Icon(Icons.account_circle),
            onPressed: () {
              if (user == null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await SupabaseManager.client.auth.signOut();
              context.read<UserManager>().setUser(null);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Logged out")),
              );
            },
          ),
        ],
      ),
      body: const DataTableRows(),
    );
  }
}
