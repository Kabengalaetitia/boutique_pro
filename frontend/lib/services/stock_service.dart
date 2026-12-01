import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

class StockService {
  // =====================================================
  // OUTILS COMMUNS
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

  static List<dynamic> _extractList(dynamic data) {
    if (data is List) return data;

    if (data is Map) {
      if (data['data'] is List) {
        return List<dynamic>.from(data['data']);
      }
    }

    return [];
  }

  static Map<String, dynamic> _formatResponse(http.Response response) {
    final data = _decodeResponse(response);

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data is Map &&
        data['status'] == 'success') {
      return {
        'success': true,
        'message': data['message'] ?? 'Opération réussie.',
        'data': data,
      };
    }

    return {
      'success': false,
      'message': data is Map
          ? data['message'] ?? 'Une erreur est survenue.'
          : 'Réponse invalide du serveur (HTTP ${response.statusCode}).',
      'statusCode': response.statusCode,
    };
  }

  static Future<Map<String, dynamic>> _request({
    required String method,
    required String endpoint,
    Map<String, dynamic>? body,
  }) async {
    try {
      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
        };
      }

      final uri = Uri.parse('${AuthService.baseUrl}$endpoint');
      final headers = _headers(token);
      late http.Response response;

      switch (method) {
        case 'GET':
          response = await http.get(uri, headers: headers);
          break;
        case 'POST':
          response = await http.post(
            uri,
            headers: headers,
            body: jsonEncode(body ?? {}),
          );
          break;
        default:
          return {'success': false, 'message': 'Méthode HTTP non autorisée.'};
      }

      return _formatResponse(response);
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur de communication avec le serveur : $e',
      };
    }
  }

  // =====================================================
  // 1. HISTORIQUE DES MOUVEMENTS
  // GET /api/stock/movements
  // =====================================================

  static Future<Map<String, dynamic>> fetchMovements({
    int? productId,
    String? type,
    int limit = 100,
  }) async {
    final parameters = <String, String>{
      'limit': limit.clamp(1, 500).toString(),
    };

    if (productId != null && productId > 0) {
      parameters['product_id'] = productId.toString();
    }

    if (type != null && type.isNotEmpty) {
      parameters['type_mouvement'] = type;
    }

    final uri = Uri.parse('${AuthService.baseUrl}/stock/movements')
        .replace(queryParameters: parameters);

    try {
      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
          'data': <dynamic>[],
        };
      }

      final response = await http.get(uri, headers: _headers(token));

      final result = _formatResponse(response);

      if (result['success'] == true) {
        result['data'] = _extractList(result['data']);
      } else {
        result['data'] = <dynamic>[];
      }

      return result;
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur de communication avec le serveur : $e',
        'data': <dynamic>[],
      };
    }
  }

  // =====================================================
  // 2. ALERTES DE STOCK
  // GET /api/stock/alerts
  // =====================================================

  static Future<Map<String, dynamic>> fetchStockAlerts() async {
    final result = await _request(method: 'GET', endpoint: '/stock/alerts');

    if (result['success'] == true) {
      result['data'] = _extractList(result['data']);
    } else {
      result['data'] = <dynamic>[];
    }

    return result;
  }

  // =====================================================
  // 3. ENTRÉE DE STOCK
  // POST /api/stock/entries
  // =====================================================

  static Future<Map<String, dynamic>> createStockEntry({
    required int productId,
    required int quantity,
    int? supplierId,
    String? motif,
  }) async {
    if (productId <= 0 || quantity <= 0) {
      return {'success': false, 'message': 'Produit ou quantité invalide.'};
    }

    final body = <String, dynamic>{
      'produit_id': productId,
      'quantite': quantity,
      'motif': motif?.trim().isNotEmpty == true
          ? motif!.trim()
          : 'REAPPROVISIONNEMENT_FOURNISSEUR',
    };

    if (supplierId != null && supplierId > 0) {
      body['fournisseur_id'] = supplierId;
    }

    return _request(method: 'POST', endpoint: '/stock/entries', body: body);
  }

  // =====================================================
  // 4. SORTIE DE STOCK
  // POST /api/stock/exits
  // =====================================================

  static Future<Map<String, dynamic>> createStockExit({
    required int productId,
    required int quantity,
    required String motif,
  }) async {
    if (productId <= 0 || quantity <= 0) {
      return {'success': false, 'message': 'Produit ou quantité invalide.'};
    }

    if (motif.trim().isEmpty) {
      return {
        'success': false,
        'message': 'Le motif de sortie est obligatoire.',
      };
    }

    return _request(
      method: 'POST',
      endpoint: '/stock/exits',
      body: {
        'produit_id': productId,
        'quantite': quantity,
        'motif': motif.trim(),
      },
    );
  }
}
