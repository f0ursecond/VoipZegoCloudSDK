import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<void> register(String email, String password, String username) async {
    try {
      await _supabase.auth.signUp(email: email, password: password, data: {'display_name': username});
    } catch (e) {
      throw Exception(e);
    }
  }

  Future<String> login(String email, String password) async {
    AuthResponse? res;
    try {
      res = await _supabase.auth.signInWithPassword(email: email, password: password);
    } catch (e) {
      throw Exception(e);
    }

    return res.user!.id;
  }

  String? getCurrentUserID() {
    final user = _supabase.auth.currentUser;
    return user?.id;
  }

  bool isLoggedIn() {
    final user = _supabase.auth.currentUser;
    return user != null;
  }

  Future<void> logout() async {
    await _supabase.auth.signOut();
  }

  Future<String?> lookupUserByPhone(String phoneNumber) async {
    final result = await _supabase.from('profiles').select('id').eq('phone', phoneNumber).maybeSingle();
    return result?['id'];
  }
}
