import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseManager {
  static const String supabaseUrl = 'DB URL'; // TODO: DB URL HERE
  static const String supabaseAnonKey = 'API KEY'; // TODO: API KEY HERE

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
    );

    final session = Supabase.instance.client.auth.currentSession;

    if (session == null) {
      print('🟡 You are anonymous — no Authorization header will be sent.');
    } else {
      print('🟢 You are authenticated.');
      print('Access token: ${session.accessToken}');
    }
  }

  static SupabaseClient get client => Supabase.instance.client;
}
