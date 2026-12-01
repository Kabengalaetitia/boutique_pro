import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';

import 'auth_service.dart';

class ProductService {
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

  static List<dynamic> _extractList(dynamic data, List<String> possibleKeys) {
    if (data is List) return data;

    if (data is Map<String, dynamic>) {
      for (final key in possibleKeys) {
        if (data[key] is List) {
          return data[key] as List<dynamic>;
        }
      }
    }

    return [];
  }

  // =====================================================
  // 1. RÉCUPÉRER LES CATÉGORIES
  // Table : Categories
  // =====================================================

  static Future<List<dynamic>> fetchCategories() async {
    try {
      final token = await _getToken();

      final response = await http.get(
        Uri.parse('${AuthService.baseUrl}/categories'),
        headers: _headers(token),
      );

      if (response.statusCode == 200) {
        final data = _decodeResponse(response);

        return _extractList(data, ['categories', 'data']);
      }

      return [];
    } catch (e) {
      return [];
    }
  }

  // =====================================================
  // 2. RÉCUPÉRER LES PRODUITS
  // Table : Produits
  // =====================================================

  static Future<List<dynamic>> fetchProducts({
    String? search,
    int? categoryId,
  }) async {
    try {
      final token = await _getToken();

      final queryParameters = <String, String>{};

      if (search != null && search.trim().isNotEmpty) {
        queryParameters['search'] = search.trim();
      }

      if (categoryId != null && categoryId > 0) {
        queryParameters['category_id'] = categoryId.toString();
      }

      final uri = Uri.parse('${AuthService.baseUrl}/products')
          .replace(queryParameters: queryParameters);

      final response = await http.get(uri, headers: _headers(token));

      if (response.statusCode == 200) {
        final data = _decodeResponse(response);

        return _extractList(data, ['produits', 'products', 'data']);
      }

      return [];
    } catch (e) {
      return [];
    }
  }

  // =====================================================
  // 3. OUTIL COMMUN POUR LES OPERATIONS ADMINISTRATEUR
  // =====================================================

  static Future<Map<String, dynamic>> _adminRequest({
    required String method,
    required Uri uri,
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

      final headers = _headers(token);
      late http.Response response;

      switch (method) {
        case 'POST':
          response = await http.post(
            uri,
            headers: headers,
            body: jsonEncode(body ?? {}),
          );
          break;

        case 'PUT':
          response = await http.put(
            uri,
            headers: headers,
            body: jsonEncode(body ?? {}),
          );
          break;

        case 'DELETE':
          response = await http.delete(uri, headers: headers);
          break;

        default:
          return {'success': false, 'message': 'Méthode HTTP non autorisée.'};
      }

      final data = _decodeResponse(response);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data is Map &&
          data['status'] == 'success') {
        return {
          'success': true,
          'message': data['message'] ?? 'Opération réussie.',
          'data': data['data'],
        };
      }

      return {
        'success': false,
        'message': data is Map
            ? data['message'] ?? 'Erreur lors de l’opération.'
            : 'Réponse invalide du serveur (HTTP ${response.statusCode}).',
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
  // ENVOYER UNE IMAGE DE PRODUIT AU SERVEUR
  // =====================================================


  static Future<Map<String, dynamic>> uploadProductImage(
    PlatformFile file,
  ) async {
    try {
      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Session expirée. Veuillez vous reconnecter.',
        };
      }

      // Lire le fichier sélectionné depuis son chemin local
      final fileBytes = await file.xFile.readAsBytes();

      if (fileBytes.isEmpty) {
        return {
          'success': false,
          'message': 'Impossible de lire cette image.',
        };
      }

      final uri = Uri.parse(
        '${AuthService.baseUrl}/products/upload-image',
      );

      final request = http.MultipartRequest('POST', uri);

      request.headers['Authorization'] = 'Bearer $token';
      request.headers['Accept'] = 'application/json';

      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          fileBytes,
          filename: file.name,
        ),
      );

      final streamedResponse = await request.send();

      final response = await http.Response.fromStream(
        streamedResponse,
      );

      final data = _decodeResponse(response);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data is Map &&
          data['status'] == 'success') {
        return {
          'success': true,
          'message': data['message'] ?? 'Image envoyée avec succès.',
          'image': data['image'],
        };
      }

      return {
        'success': false,
        'message': data is Map
            ? data['message'] ?? 'Échec de l’envoi de l’image.'
            : 'Réponse invalide du serveur.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Erreur lors de l’envoi de l’image : $e',
      };
    }
  }

  // =====================================================
  // 4. AJOUTER UN PRODUIT
  // =====================================================

  static Future<Map<String, dynamic>> createProduct({
    required String nom,
    required String codeReference,
    required int categorieId,
    required double prixAchat,
    required double prixVente,
    int stockActuel = 0,
    int seuilAlerte = 5,
    String? description,
    String? adresseImage,
  }) async {
    return _adminRequest(
      method: 'POST',
      uri: Uri.parse('${AuthService.baseUrl}/products'),
      body: {
        'nom': nom.trim(),
        'code_reference': codeReference.trim(),
        'categorie_id': categorieId,
        'prix_achat': prixAchat,
        'prix_vente': prixVente,
        'stock_actuel': stockActuel,
        'seuil_alerte': seuilAlerte,
        'description': description?.trim() ?? '',
        'adresse_image': adresseImage?.trim() ?? '',
      },
    );
  }

  // =====================================================
  // 5. MODIFIER UN PRODUIT
  // =====================================================

  static Future<Map<String, dynamic>> updateProduct({
    required int id,
    required String nom,
    required String codeReference,
    required int categorieId,
    required double prixAchat,
    required double prixVente,
    required int seuilAlerte,
    String? description,
    String? adresseImage,
  }) async {
    return _adminRequest(
      method: 'PUT',
      uri: Uri.parse('${AuthService.baseUrl}/products/$id'),
      body: {
        'nom': nom.trim(),
        'code_reference': codeReference.trim(),
        'categorie_id': categorieId,
        'prix_achat': prixAchat,
        'prix_vente': prixVente,
        'seuil_alerte': seuilAlerte,
        'description': description?.trim() ?? '',
        'adresse_image': adresseImage?.trim() ?? '',
      },
    );
  }

  // =====================================================
  // 6. SUPPRIMER UN PRODUIT
  // =====================================================

  static Future<Map<String, dynamic>> deleteProduct(int id) async {
    return _adminRequest(
      method: 'DELETE',
      uri: Uri.parse('${AuthService.baseUrl}/products/$id'),
    );
  }

  // =====================================================
  // 7. ENCAISSER UNE VENTE
  // Tables :
  // Ventes
  // Lignes_vente
  // Paiements
  // =====================================================

  static Future<Map<String, dynamic>> checkoutSale({
    required List<Map<String, dynamic>> items,
    required String modePaiement,
    int? clientId,
  }) async {
    try {
      final token = await _getToken();

      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Vous devez vous connecter avant de réaliser une vente.',
        };
      }

      if (items.isEmpty) {
        return {
          'success': false,
          'message': 'Ajoutez au moins un produit à la vente.',
        };
      }

      // Vérifier le mode de paiement
      const modesAutorises = ['ESPECES', 'MOBILE_MONEY', 'CARTE', 'AUTRE'];

      final mode = modePaiement.trim().toUpperCase();

      if (!modesAutorises.contains(mode)) {
        return {'success': false, 'message': 'Mode de paiement non valide.'};
      }

      // Préparer les articles pour le backend
      final List<Map<String, dynamic>> articles = [];

      for (final item in items) {
        final produitId = int.tryParse(
          (item['produit_id'] ?? item['id'] ?? '').toString(),
        );

        final quantite = int.tryParse(
          (item['quantite'] ?? item['quantity'] ?? '').toString(),
        );

        if (produitId == null ||
            produitId <= 0 ||
            quantite == null ||
            quantite <= 0) {
          return {
            'success': false,
            'message': 'Un produit ou une quantité est invalide.',
          };
        }

        articles.add({'produit_id': produitId, 'quantite': quantite});
      }

      // Envoyer la vente au backend
      final response = await http.post(
        Uri.parse('${AuthService.baseUrl}/sales'),
        headers: _headers(token),
        body: jsonEncode({
          'articles': articles,
          'mode_paiement': mode,
          'client_id': clientId,
        }),
      );

      final data = _decodeResponse(response);

      // IMPORTANT :
      // Le backend retourne status = success,
      // et non success = true.
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data is Map &&
          data['status'] == 'success') {
        return {
          'success': true,
          'message': data['message'] ?? 'Vente enregistrée avec succès.',
          'data': data,
          'recu': data['recu'],
        };
      }

      return {
        'success': false,
        'message': data is Map
            ? data['message'] ?? 'Erreur lors de la validation de la vente.'
            : 'Réponse invalide du serveur (HTTP ${response.statusCode}).',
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
