
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';

class UserApiService {
  static Future<Map<String, String>> _headers() async {
    final token = await ApiService.getToken();

    if (token == null || token.isEmpty) {
      throw Exception('Session expirée. Veuillez vous reconnecter.');
    }

    return {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
  }

  static Map<String, dynamic> _decode(http.Response response) {
    try {
      final value = jsonDecode(response.body);

      if (value is Map<String, dynamic>) {
        return value;
      }

      throw Exception('Réponse serveur invalide.');
    } on FormatException {
      throw Exception('Réponse serveur invalide.');
    }
  }

  static String _message(Map<String, dynamic> data) =>
      (data['message'] ?? data['error'] ?? 'Une erreur est survenue.')
          .toString();

  // =====================================================
  // 1. CONSULTER LES UTILISATEURS
  // =====================================================

  static Future<List<Map<String, dynamic>>> getUsers() async {
    final response = await http
        .get(
          Uri.parse('${ApiService.baseUrl}/api/users'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 20));

    final data = _decode(response);

    if (response.statusCode == 200) {
      final users = data['users'];

      if (users is List) {
        return users
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }

      throw Exception('La liste des utilisateurs est invalide.');
    }

    throw Exception(_message(data));
  }

  // =====================================================
  // 2. CREER UN UTILISATEUR
  // =====================================================

  static Future<void> createUser({
    required String username,
    required String fullName,
    required String password,
    required String role,
    required List<int> sectorIds,
  }) async {
    final response = await http
        .post(
          Uri.parse('${ApiService.baseUrl}/api/users'),
          headers: await _headers(),
          body: jsonEncode({
            'username': username,
            'full_name': fullName,
            'password': password,
            'role': role,
            'sector_ids': sectorIds,
          }),
        )
        .timeout(const Duration(seconds: 20));

    final data = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data));
    }
  }

  // =====================================================
  // 3. MODIFIER UN UTILISATEUR
  // =====================================================

  static Future<void> updateUser({
    required int userId,
    required String fullName,
    required String role,
    required List<int> sectorIds,
    String? password,
  }) async {
    final body = <String, dynamic>{
      'full_name': fullName,
      'role': role,
      'sector_ids': sectorIds,
    };

    if (password != null && password.isNotEmpty) {
      body['password'] = password;
    }

    final response = await http
        .put(
          Uri.parse('${ApiService.baseUrl}/api/users/$userId'),
          headers: await _headers(),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));

    final data = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data));
    }
  }

  // =====================================================
  // 4. ACTIVER / DESACTIVER UN UTILISATEUR
  // =====================================================

  static Future<void> setUserStatus({
    required int userId,
    required bool isActive,
  }) async {
    final response = await http
        .patch(
          Uri.parse('${ApiService.baseUrl}/api/users/$userId/status'),
          headers: await _headers(),
          body: jsonEncode({
            'is_active': isActive,
          }),
        )
        .timeout(const Duration(seconds: 20));

    final data = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data));
    }
  }

  // =====================================================
  // 5. SUPPRESSION LOGIQUE D'UN UTILISATEUR
  // =====================================================

  static Future<void> deleteUser({
    required int userId,
  }) async {
    final response = await http
        .delete(
          Uri.parse('${ApiService.baseUrl}/api/users/$userId'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 20));

    final data = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data));
    }
  }

  // =====================================================
  // 6. CHANGER SON PROPRE MOT DE PASSE
  // Tous les utilisateurs authentifiés
  // =====================================================

  static Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await http
        .post(
          Uri.parse('${ApiService.baseUrl}/api/users/change-password'),
          headers: await _headers(),
          body: jsonEncode({
            'current_password': currentPassword,
            'new_password': newPassword,
          }),
        )
        .timeout(const Duration(seconds: 20));

    final data = _decode(response);

    if (response.statusCode == 200) {
      return _message(data);
    }

    throw Exception(_message(data));
  }
}
