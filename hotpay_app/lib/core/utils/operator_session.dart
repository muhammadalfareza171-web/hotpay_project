import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import 'operator_profile_store.dart';

/// Sesi operator HotPay. Kredensial divalidasi oleh server (tidak ada kata sandi di aplikasi).
class OperatorSession {
  OperatorSession._();

  static const String _kOperator = 'is_operator';
  static SharedPreferences? _prefs;

  static bool isOperator = false;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final token = await ApiService.getToken();
    isOperator = (_prefs?.getBool(_kOperator) ?? false) && token != null && token.isNotEmpty;
  }

  /// Panggil setelah server menerima login operator.
  static void loginAsOperator() {
    isOperator = true;
    _prefs?.setBool(_kOperator, true);
  }

  static void logout() {
    isOperator = false;
    _prefs?.remove(_kOperator);
    OperatorProfileStore.instance.clear();
    ApiService.logout(operator: true);
  }

  static void expire() {
    isOperator = false;
    _prefs?.remove(_kOperator);
    OperatorProfileStore.instance.clear();
  }
}
