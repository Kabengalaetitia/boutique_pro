
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
// Adresse de l'API Node.js, configurable au moment de la compilation.
static const String baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:5000/api',
);

  // =====================================================
  // CONNEXION ADMINISTRATEUR OU CLIENT
  // =====================================================

  static Future<Map<String, dynamic>> login(
    String email,
    String password,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      );

      final dynamic decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        return {
          'success': false,
          'message': 'Réponse invalide du serveur.',
        };
      }

      final data = decoded;

      if (response.statusCode == 200 &&
          (data['status'] == 'success' ||
              data['success'] == true)) {
        final user = data['user'];

        if (user is! Map<String, dynamic>) {
          return {
            'success': false,
            'message': 'Les informations utilisateur sont invalides.',
          };
        }

        final token = data['token'];
        final role = user['role'];
        final nom = user['nom'];
        final userEmail = user['email'];
        final id = user['id'];

        if (token == null ||
            token.toString().isEmpty ||
            role == null ||
            userEmail == null ||
            id == null) {
          return {
            'success': false,
            'message': 'Certaines informations de connexion sont manquantes.',
          };
        }

        if (role != 'admin' && role != 'client') {
          return {
            'success': false,
            'message': 'Rôle utilisateur non reconnu.',
          };
        }

        final userId = int.tryParse(id.toString());

        if (userId == null) {
          return {
            'success': false,
            'message': 'Identifiant utilisateur invalide.',
          };
        }

        // Sauvegarde de la session
        final prefs = await SharedPreferences.getInstance();

        await prefs.setString('jwt_token', token.toString());
        await prefs.setString('user_role', role.toString());
        await prefs.setString('user_nom', nom?.toString() ?? '');
        await prefs.setString('user_email', userEmail.toString());
        await prefs.setInt('user_id', userId);

        return {
          'success': true,
          'user': user,
          'message': data['message'] ?? 'Connexion réussie.',
        };
      }

      return {
        'success': false,
        'message': data['message'] ??
            'Email ou mot de passe incorrect.',
      };
    } catch (e) {
      return {
        'success': false,
        'message':
            'Impossible de joindre le serveur. Vérifie que Node.js fonctionne sur le port 5000.',
      };
    }
  }

  // =====================================================
  // INSCRIPTION D'UN NOUVEAU CLIENT
  // =====================================================

  static Future<Map<String, dynamic>> register({
    required String nom,
    required String email,
    required String password,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'nom': nom.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
        }),
      );

      final dynamic decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        return {
          'success': false,
          'message': 'Réponse invalide du serveur.',
        };
      }

      if (response.statusCode == 201 &&
          decoded['status'] == 'success') {
        final user = decoded['user'];
        final token = decoded['token'];

        if (user is! Map<String, dynamic> ||
            token == null ||
            token.toString().isEmpty) {
          return {
            'success': false,
            'message': 'Les informations du compte sont incomplètes.',
          };
        }

        final id = int.tryParse(user['id'].toString());

        if (id == null) {
          return {
            'success': false,
            'message': 'Identifiant utilisateur invalide.',
          };
        }

        // Enregistrer automatiquement la session du nouveau client.
        final prefs = await SharedPreferences.getInstance();

        await prefs.setString('jwt_token', token.toString());
        await prefs.setString('user_role', 'client');
        await prefs.setString(
          'user_nom',
          user['nom']?.toString() ?? '',
        );
        await prefs.setString(
          'user_email',
          user['email']?.toString() ?? '',
        );
        await prefs.setInt('user_id', id);

        return {
          'success': true,
          'user': user,
          'message': decoded['message'] ??
              'Votre compte a été créé avec succès.',
        };
      }

      return {
        'success': false,
        'message': decoded['message'] ??
            'Impossible de créer le compte.',
      };
    } catch (e) {
      return {
        'success': false,
        'message':
            'Impossible de contacter le serveur. Vérifiez que Node.js fonctionne.',
      };
    }
  }

  // =====================================================
  // DÉCONNEXION
  // =====================================================

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove('jwt_token');
    await prefs.remove('user_role');
    await prefs.remove('user_nom');
    await prefs.remove('user_email');
    await prefs.remove('user_id');
  }

  // =====================================================
  // RÉCUPÉRER LA SESSION ACTIVE
  // =====================================================

  static Future<Map<String, dynamic>> getSession() async {
    final prefs = await SharedPreferences.getInstance();

    return {
      'token': prefs.getString('jwt_token'),
      'role': prefs.getString('user_role'),
      'nom': prefs.getString('user_nom'),
      'email': prefs.getString('user_email'),
      'id': prefs.getInt('user_id'),
    };
  }

  // =====================================================
  // VÉRIFIER SI UN UTILISATEUR EST CONNECTÉ
  // =====================================================

  static Future<bool> isLoggedIn() async {
    final token = await getToken();

    return token != null && token.isNotEmpty;
  }

  // =====================================================
  // RÉCUPÉRER LE TOKEN JWT
  // =====================================================

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();

    return prefs.getString('jwt_token');
  }
}
