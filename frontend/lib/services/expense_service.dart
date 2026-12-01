import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

class ExpenseService {
  // Récupérer le token de l'administrateur connecté.
  static Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  // Préparer les en-têtes HTTP.
  static Future<Map<String, String>> _headers() async {
    final token = await _getToken();

    if (token == null || token.isEmpty) {
      throw Exception('Session expirée. Veuillez vous reconnecter.');
    }

    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // Décoder une réponse JSON.
  static Map<String, dynamic> _decodeResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }

      return {'data': decoded};
    } catch (_) {
      return {
        'message': response.body.isNotEmpty
            ? response.body
            : 'Réponse invalide du serveur.',
      };
    }
  }

  // =====================================================
  // 1. CONSULTER TOUTES LES DÉPENSES
  // =====================================================

  static Future<List<Map<String, dynamic>>> fetchExpenses() async {
    final url = Uri.parse('${AuthService.baseUrl}/expenses');

    final response = await http.get(url, headers: await _headers());

    final result = _decodeResponse(response);

    if (response.statusCode != 200 || result['status'] != 'success') {
      throw Exception(
        result['message'] ?? 'Impossible de récupérer les dépenses.',
      );
    }

    final data = result['data'];

    if (data is! List) {
      return [];
    }

    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  // =====================================================
  // 2. ENREGISTRER UNE NOUVELLE DÉPENSE
  // =====================================================

  static Future<Map<String, dynamic>> createExpense({
    required String motif,
    required double montant,
    required String categorie,
  }) async {
    final url = Uri.parse('${AuthService.baseUrl}/expenses');

    final response = await http.post(
      url,
      headers: await _headers(),
      body: jsonEncode({
        'motif': motif.trim(),
        'montant': montant,
        'categorie': categorie.trim(),
      }),
    );

    final result = _decodeResponse(response);

    if (response.statusCode != 201 || result['status'] != 'success') {
      throw Exception(
        result['message'] ?? 'Impossible d’enregistrer la dépense.',
      );
    }

    return result;
  }
}
