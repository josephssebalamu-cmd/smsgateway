import 'package:shared_preferences/shared_preferences.dart';

import '../supabase_client.dart';

class AuthService {
  static const String adminFlagKey = 'is_admin';

  Future<bool> verifyAdminPassword({
    required String username,
    required String password,
  }) async {
    final verified = await GatewaySupabase.client.rpc(
      'verify_admin_password',
      params: {
        'p_username': username,
        'p_password': password,
      },
    );
    if (verified == true) {
      await setAdminFlag(true);
    }
    return verified == true;
  }

  Future<bool> isAdmin(String phone) async {
    final row = await GatewaySupabase.client
        .from('users')
        .select('role')
        .eq('phone', phone)
        .maybeSingle();
    return row?['role']?.toString() == 'admin';
  }

  Future<bool> verifyAdminLogin({
    required String phone,
    required String pin,
  }) async {
    final isAdminUser = await isAdmin(phone);
    if (!isAdminUser) return false;

    final verified = await GatewaySupabase.client.rpc(
      'verify_market_pin',
      params: {'p_phone': phone, 'p_pin': pin},
    );
    if (verified == true) {
      await setAdminFlag(true);
    }
    return verified == true;
  }

  static Future<void> setAdminFlag(bool value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(adminFlagKey, value);
  }

  static Future<bool> isAdminSession() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(adminFlagKey) ?? false;
  }

  static Future<void> logoutAdmin() async {
    await setAdminFlag(false);
  }
}
