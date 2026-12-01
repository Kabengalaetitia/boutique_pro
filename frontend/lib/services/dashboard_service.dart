
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

class DashboardService {
  static Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token') ?? '';
  }

  static Future<Map<String, dynamic>> fetchStats() async {
    try {
      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
        };
      }

      final response = await http.get(
        Uri.parse('${AuthService.baseUrl}/dashboard/summary'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      final dynamic decoded = jsonDecode(response.body);

      if (response.statusCode == 200 &&
          decoded is Map<String, dynamic> &&
          decoded['status'] == 'success') {
        return {
          'success': true,
          'data': decoded,
        };
      }

      return {
        'success': false,
        'message': decoded is Map
            ? decoded['message']?.toString() ??
                'Erreur HTTP ${response.statusCode}'
            : 'Réponse invalide du serveur.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur de connexion : $e',
      };
    }
  }

  static Future<List<dynamic>> fetchStockAlerts() async {
    try {
      final token = await _getToken();

      if (token.isEmpty) return [];

      final response = await http.get(
        Uri.parse('${AuthService.baseUrl}/stock/alerts'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode != 200) return [];

      final dynamic decoded = jsonDecode(response.body);

      if (decoded is List) return decoded;

      if (decoded is Map<String, dynamic>) {
        final alerts = decoded['alerts'] ?? decoded['data'];

        if (alerts is List) return alerts;
      }

      return [];
    } catch (e) {
      return [];
    }
  }
}
