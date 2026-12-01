import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

class SalesService {
  // =====================================================
  // 1. OUTILS COMMUNS
  // =====================================================

  static Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token') ?? '';
  }

  static Map<String, String> _headers(String token) {
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static dynamic _decodeResponse(http.Response response) {
    try {
      return jsonDecode(response.body);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _toMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return {};
  }

  // =====================================================
  // 2. RÉCUPÉRER L'HISTORIQUE DES VENTES
  // GET /sales
  // ADMINISTRATEUR UNIQUEMENT
  // =====================================================

  static Future<Map<String, dynamic>> fetchSales({
    String? dateDebut,
    String? dateFin,
    String? statut,
  }) async {
    try {
      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
        };
      }

      final queryParameters = <String, String>{};

      if (dateDebut != null && dateDebut.trim().isNotEmpty) {
        queryParameters['date_debut'] = dateDebut.trim();
      }

      if (dateFin != null && dateFin.trim().isNotEmpty) {
        queryParameters['date_fin'] = dateFin.trim();
      }

      if (statut != null && statut.trim().isNotEmpty) {
        queryParameters['statut'] = statut.trim();
      }

      final uri = Uri.parse('${AuthService.baseUrl}/sales')
          .replace(queryParameters: queryParameters);

      final response = await http.get(uri, headers: _headers(token));

      final decoded = _decodeResponse(response);
      final data = _toMap(decoded);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final sales = data['data'];

        return {
          'success': true,
          'data': sales is List ? sales : <dynamic>[],
          'total_ventes': data['total_ventes'] ?? 0,
          'cumul_chiffre_affaires': data['cumul_chiffre_affaires'] ?? 0,
          'cumul_benefice_brut': data['cumul_benefice_brut'] ?? 0,
        };
      }

      return {
        'success': false,
        'message':
            data['message'] ??
            'Impossible de récupérer l’historique des ventes.',
        'statusCode': response.statusCode,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur de communication avec le serveur : $e',
      };
    }
  }

  // =====================================================
  // 3. CONSULTER LE DÉTAIL D'UNE VENTE
  // GET /sales/:id
  // ADMINISTRATEUR OU CLIENT PROPRIÉTAIRE
  // =====================================================

  static Future<Map<String, dynamic>> fetchSaleById(int id) async {
    try {
      if (id <= 0) {
        return {'success': false, 'message': 'Identifiant de vente invalide.'};
      }

      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
        };
      }

      final response = await http.get(
        Uri.parse('${AuthService.baseUrl}/sales/$id'),
        headers: _headers(token),
      );

      final decoded = _decodeResponse(response);
      final data = _toMap(decoded);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        return {
          'success': true,
          'data': _toMap(data['data']),
          'message': data['message'] ?? 'Vente récupérée avec succès.',
        };
      }

      return {
        'success': false,
        'message':
            data['message'] ??
            'Impossible de récupérer les détails de cette vente.',
        'statusCode': response.statusCode,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur de communication avec le serveur : $e',
      };
    }
  }

  // =====================================================
  // 4. ANNULER UNE VENTE
  // POST /sales/:id/cancel
  // ADMINISTRATEUR UNIQUEMENT
  // =====================================================

  static Future<Map<String, dynamic>> cancelSale(int id) async {
    try {
      if (id <= 0) {
        return {'success': false, 'message': 'Identifiant de vente invalide.'};
      }

      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
        };
      }

      final response = await http.post(
        Uri.parse('${AuthService.baseUrl}/sales/$id/cancel'),
        headers: _headers(token),
      );

      final decoded = _decodeResponse(response);
      final data = _toMap(decoded);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        return {
          'success': true,
          'message': data['message'] ?? 'Vente annulée avec succès.',
          'data': data['data'],
        };
      }

      return {
        'success': false,
        'message': data['message'] ?? 'Impossible d’annuler cette vente.',
        'statusCode': response.statusCode,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur de communication avec le serveur : $e',
      };
    }
  }
}
