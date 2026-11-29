
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class ApiService {
  static const String baseUrl = 'https://zero-anomalie-backend-production.up.railway.app';
  static const FlutterSecureStorage _storage =
      FlutterSecureStorage();

  static const String _tokenKey = 'zero_anomalie_access_token';

  // Cache mémoire des photos : évite les téléchargements répétés.
  // Limité à 80 photos pour maîtriser l'utilisation de la mémoire.
  static final Map<int, Future<Uint8List>> _photoCache = {};
  static const int _maxCachedPhotos = 80;

  static void _clearPhotoCache() {
    _photoCache.clear();
  }

  // =====================================================
  // GESTION DES ERREURS ET DES REPONSES
  // =====================================================

  static Map<String, dynamic> _decodeResponse(
    http.Response response,
  ) {
    try {
      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      throw Exception('Format de réponse serveur invalide.');
    } on FormatException {
      throw Exception('Réponse du serveur invalide.');
    }
  }

  static String _errorMessage(Map<String, dynamic> data) {
    return (data['message'] ??
            data['error'] ??
            'Une erreur est survenue.')
        .toString();
  }

  static Future<Map<String, String>> _authHeaders() async {
    final token = await getToken();

    if (token == null || token.isEmpty) {
      throw Exception('Aucune session active. Veuillez vous connecter.');
    }

    return {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    };
  }

  static Future<void> _checkUnauthorized(
    int statusCode,
  ) async {
    if (statusCode == 401) {
      await logout();
    }
  }

  // =====================================================
  // AUTHENTIFICATION
  // =====================================================

  static Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/api/auth/login');

    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'username': username,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 20));

      final data = _decodeResponse(response);

      if (response.statusCode == 200) {
        final token = data['access_token'];

        if (token == null || token.toString().isEmpty) {
          throw Exception('Le serveur n’a pas retourné de token.');
        }

        // Une nouvelle session ne doit jamais réutiliser les photos
        // téléchargées pendant une session précédente.
        _clearPhotoCache();

        await _storage.write(
          key: _tokenKey,
          value: token.toString(),
        );

        return data;
      }

      throw Exception(_errorMessage(data));
    } on http.ClientException {
      throw Exception('Impossible de contacter le serveur.');
    } on FormatException {
      throw Exception('Réponse du serveur invalide.');
    }
  }

  static Future<String?> getToken() {
    return _storage.read(key: _tokenKey);
  }

  static Future<void> logout() async {
    _clearPhotoCache();
    await _storage.delete(key: _tokenKey);
  }

  static Future<Map<String, dynamic>> getMe() async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/auth/me'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      return data;
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // DASHBOARD
  // =====================================================

  static Future<Map<String, dynamic>> getDashboard() async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/dashboard'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      final dashboard = data['dashboard'];

      if (dashboard is Map<String, dynamic>) {
        return dashboard;
      }

      throw Exception('Données du dashboard invalides.');
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // CHALLENGE TECHNICIEN
  // =====================================================

  static Future<List<Map<String, dynamic>>> getTechnicianChallenge() async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/dashboard/challenge'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      final challenge = data['challenge'];

      if (challenge is List) {
        return challenge
            .whereType<Map<String, dynamic>>()
            .toList();
      }

      throw Exception('Classement des techniciens invalide.');
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // ANOMALIES
  // =====================================================

  static Future<List<Map<String, dynamic>>> getAnomalies({
    String? reference,
  }) async {
    final headers = await _authHeaders();

    final query = <String, String>{};
    if (reference != null && reference.trim().isNotEmpty) {
      query['reference'] = reference.trim();
    }

    final uri = Uri.parse('$baseUrl/api/anomalies').replace(
      queryParameters: query.isEmpty ? null : query,
    );

    final response = await http
        .get(
          uri,
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      final anomalies = data['anomalies'];

      if (anomalies is List) {
        return anomalies
            .whereType<Map<String, dynamic>>()
            .toList();
      }

      throw Exception('Liste des anomalies invalide.');
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // SUPPRESSION D'UNE ANOMALIE - ADMIN UNIQUEMENT
  // =====================================================

  static Future<void> deleteAnomaly(int anomalyId) async {
    final headers = await _authHeaders();

    final response = await http
        .delete(
          Uri.parse('$baseUrl/api/anomalies/$anomalyId'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return;
    }

    await _checkUnauthorized(response.statusCode);

    final data = _decodeResponse(response);
    throw Exception(_errorMessage(data));
  }

  static Future<Map<String, dynamic>> getAnomalyDetail(
    int anomalyId,
  ) async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/anomalies/$anomalyId'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      final anomaly = data['anomaly'];

      if (anomaly is Map<String, dynamic>) {
        return anomaly;
      }

      throw Exception('Détail de l’anomalie invalide.');
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // CATEGORIES
  // =====================================================

  static Future<List<Map<String, dynamic>>> getCategories() async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/categories'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      final categories = data['categories'];

      if (categories is List) {
        return categories
            .whereType<Map<String, dynamic>>()
            .where((item) => item['is_active'] == true)
            .toList();
      }

      throw Exception('Liste des catégories invalide.');
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // SECTEURS
  // =====================================================

  static Future<List<Map<String, dynamic>>> getSectors() async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/sectors'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 20));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      final sectors = data['sectors'];

      if (sectors is List) {
        return sectors
            .whereType<Map<String, dynamic>>()
            .where((item) => item['is_active'] == true)
            .toList();
      }

      throw Exception('Liste des secteurs invalide.');
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // CREATION D'UNE DECLARATION AVEC PHOTOS
  // =====================================================

  static Future<Map<String, dynamic>> createAnomaly({
    required int sectorId,
    required int categoryId,
    required String title,
    required String description,
    required String declarationMethod,
    required List<XFile> photos,
    String? latitude,
    String? longitude,
    String? locationAddress,
  }) async {
    if (photos.isEmpty) {
      throw Exception('Ajoutez au moins une photo.');
    }

    if (photos.length > 10) {
      throw Exception('Maximum 10 photos par déclaration.');
    }

    if (declarationMethod != 'SUR_PLACE' &&
        declarationMethod != 'PHOTO_RECUE') {
      throw Exception('Méthode de déclaration invalide.');
    }

    final headers = await _authHeaders();

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/anomalies'),
    );

    request.headers.addAll(headers);

    request.fields.addAll({
      'sector_id': sectorId.toString(),
      'category_id': categoryId.toString(),
      'title': title.trim(),
      'description': description.trim(),
      'declaration_method': declarationMethod,
    });

    if (latitude != null && latitude.trim().isNotEmpty) {
      request.fields['latitude'] = latitude.trim();
    }

    if (longitude != null && longitude.trim().isNotEmpty) {
      request.fields['longitude'] = longitude.trim();
    }

    if (locationAddress != null &&
        locationAddress.trim().isNotEmpty) {
      request.fields['location_address'] = locationAddress.trim();
    }

    for (final photo in photos) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'photos',
          photo.path,
          filename: photo.name,
        ),
      );
    }

    try {
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
      );

      final response = await http.Response.fromStream(
        streamedResponse,
      );

      final data = _decodeResponse(response);

      if (response.statusCode == 201) {
        final anomaly = data['anomaly'];

        if (anomaly is Map<String, dynamic>) {
          return anomaly;
        }

        throw Exception(
          'La déclaration a été enregistrée, mais la réponse est invalide.',
        );
      }

      await _checkUnauthorized(response.statusCode);
      throw Exception(_errorMessage(data));
    } on http.ClientException {
      throw Exception('Impossible de contacter le serveur.');
    }
  }

  // =====================================================
  // PHOTOS SECURISEES
  // =====================================================

  static Future<Uint8List> getAnomalyPhoto(
    int photoId,
  ) {
    // Si la photo est déjà en cours de téléchargement ou en cache,
    // on réutilise exactement la même Future.
    final cachedFuture = _photoCache.remove(photoId);
    if (cachedFuture != null) {
      // Réinsérer la clé en fin de Map pour appliquer une éviction LRU simple.
      _photoCache[photoId] = cachedFuture;
      return cachedFuture;
    }

    final photoFuture = _downloadAnomalyPhoto(photoId);
    _photoCache[photoId] = photoFuture;

    // Limiter le cache aux 80 dernières photos demandées.
    while (_photoCache.length > _maxCachedPhotos) {
      _photoCache.remove(_photoCache.keys.first);
    }

    return photoFuture;
  }

  static Future<Uint8List> _downloadAnomalyPhoto(int photoId) async {
    try {
      final headers = await _authHeaders();

      final response = await http
          .get(
            Uri.parse('$baseUrl/api/anomaly-photos/$photoId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return Uint8List.fromList(response.bodyBytes);
      }

      await _checkUnauthorized(response.statusCode);
      throw Exception('Impossible de récupérer la photo.');
    } catch (_) {
      // Ne pas conserver une erreur dans le cache : un nouvel essai
      // sera possible lors du prochain affichage de cette photo.
      _photoCache.remove(photoId);
      rethrow;
    }
  }

  // =====================================================
  // MISE A JOUR DU STATUT ET PHOTO APRES TRAITEMENT
  // =====================================================

  static Future<Map<String, dynamic>> updateAnomalyStatus({
    required int anomalyId,
    required String newStatus,
    String comment = '',
    List<XFile> photos = const [],
  }) async {
    const allowedStatuses = {
      'EN_COURS_DE_TRAITEMENT',
      'TRAITEE',
    };

    if (!allowedStatuses.contains(newStatus)) {
      throw Exception('Le statut demandé est invalide.');
    }

    if (newStatus == 'TRAITEE' && photos.isEmpty) {
      throw Exception(
        'Ajoutez au moins une photo après traitement pour clôturer l’anomalie.',
      );
    }

    if (newStatus == 'EN_COURS_DE_TRAITEMENT' && photos.isNotEmpty) {
      throw Exception(
        'La photo après traitement doit être ajoutée lors de la clôture.',
      );
    }

    if (photos.length > 10) {
      throw Exception('Maximum 10 photos autorisées.');
    }

    final headers = await _authHeaders();

    final request = http.MultipartRequest(
      'PATCH',
      Uri.parse('$baseUrl/api/anomalies/$anomalyId/status'),
    );

    request.headers.addAll(headers);
    request.fields['new_status'] = newStatus;
    request.fields['comment'] = comment.trim();

    for (final photo in photos) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'photos',
          photo.path,
          filename: photo.name,
        ),
      );
    }

    try {
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
      );

      final response = await http.Response.fromStream(streamedResponse);
      final data = _decodeResponse(response);

      if (response.statusCode == 200) {
        final anomaly = data['anomaly'];

        if (anomaly is Map<String, dynamic>) {
          return anomaly;
        }

        throw Exception(
          'Le statut a été mis à jour, mais la réponse du serveur est invalide.',
        );
      }

      await _checkUnauthorized(response.statusCode);
      throw Exception(_errorMessage(data));
    } on http.ClientException {
      throw Exception('Impossible de contacter le serveur.');
    }
  }

  // =====================================================
  // ENVOI MANUEL D'UN E-MAIL POUR UNE ANOMALIE
  // =====================================================

  static Future<String> sendManualAnomalyEmail({
    required int anomalyId,
    required List<String> recipients,
  }) async {
    final headers = await _authHeaders();

    final response = await http
        .post(
          Uri.parse('$baseUrl/api/anomalies/$anomalyId/email'),
          headers: {
            ...headers,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'recipients': recipients,
          }),
        )
        .timeout(const Duration(seconds: 60));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      return (data['message'] ?? 'E-mail envoyé.').toString();
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // RAPPORTS POWERPOINT
  // =====================================================

  static Future<Map<String, dynamic>> getReportOptions() async {
    final headers = await _authHeaders();

    final response = await http
        .get(
          Uri.parse('$baseUrl/api/reports/options'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 30));

    final data = _decodeResponse(response);

    if (response.statusCode == 200) {
      return data;
    }

    await _checkUnauthorized(response.statusCode);
    throw Exception(_errorMessage(data));
  }

  // =====================================================
  // GENERATION ET RECUPERATION DU FICHIER POWERPOINT
  // =====================================================

  static Future<Map<String, dynamic>> generatePowerPointReport({
    required String startDate,
    required String endDate,
    required List<int> sectorIds,
    required List<int> categoryIds,
  }) async {
    final headers = await _authHeaders();

    final response = await http
        .post(
          Uri.parse('$baseUrl/api/reports/powerpoint'),
          headers: {
            ...headers,
            'Content-Type': 'application/json',
            'Accept': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
          },
          body: jsonEncode({
            'start_date': startDate,
            'end_date': endDate,
            'sector_ids': sectorIds,
            'category_ids': categoryIds,
          }),
        )
        .timeout(const Duration(seconds: 180));

    if (response.statusCode == 200) {
      if (response.bodyBytes.isEmpty) {
        throw Exception('Le fichier PowerPoint reçu est vide.');
      }

      String filename =
          'rapport_zero_anomalie_${startDate.replaceAll('-', '')}_${endDate.replaceAll('-', '')}.pptx';

      final contentDisposition =
          response.headers['content-disposition'];

      if (contentDisposition != null) {
        final match = RegExp(
          r'filename="?([^";]+)"?',
          caseSensitive: false,
        ).firstMatch(contentDisposition);

        if (match != null && match.group(1) != null) {
          filename = match.group(1)!;
        }
      }

      return {
        'bytes': response.bodyBytes,
        'filename': filename,
      };
    }

    await _checkUnauthorized(response.statusCode);

    final data = _decodeResponse(response);
    throw Exception(_errorMessage(data));
  }
}
