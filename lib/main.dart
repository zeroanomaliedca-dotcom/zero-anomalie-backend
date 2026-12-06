import 'dart:io';
import 'dart:typed_data';
import 'services/user_api_service.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'services/api_service.dart';
import 'services/idle_session_guard.dart';
import 'reports_page.dart';
import 'users_page.dart';
import 'challenge_page.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  runApp(const ZeroAnomalieApp());
}

const Color primaryColor = Color(0xFF087E8B);
const Color navyColor = Color(0xFF102A43);
const Color backgroundColor = Color(0xFFF4F7FB);


/// Extrait des coordonnées GPS depuis des coordonnées simples ou un lien Google Maps.
({double latitude, double longitude})? extractGpsCoordinates(String input) {
  final value = Uri.decodeComponent(input.trim());
  final patterns = <RegExp>[
    RegExp(r'@(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)'),
    RegExp(r'!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)'),
    RegExp(r'(?:q|query|ll|center|destination)=(-?\d{1,2}\.\d+)[,%2C]+(-?\d{1,3}\.\d+)', caseSensitive: false),
    RegExp(r'(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)'),
  ];
  for (final pattern in patterns) {
    final match = pattern.firstMatch(value);
    if (match == null) continue;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat != null && lng != null && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180) {
      return (latitude: lat, longitude: lng);
    }
  }
  return null;
}

class AnomalyRecord {
  final int id;
  final String category;
  final String sector;
  final String method;
  final String description;
  final String location;
  final DateTime createdAt;
  final String technician;
  final List<XFile> photos;
  final List<int> photoIds;
  final List<String> photoTypes;
  String status;

  AnomalyRecord({
    required this.id,
    required this.category,
    required this.sector,
    required this.method,
    required this.description,
    required this.location,
    required this.createdAt,
    required this.technician,
    required this.photos,
    this.photoIds = const <int>[],
    this.photoTypes = const <String>[],
    this.status = 'En attente',
  });
}

class ZeroAnomalieApp extends StatelessWidget {
  const ZeroAnomalieApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ZÉRO ANOMALIE',
      navigatorKey: appNavigatorKey,
      builder: (context, child) {
        return IdleSessionGuard(
          navigatorKey: appNavigatorKey,
          loginPageBuilder: () => const LoginPage(),
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: backgroundColor,
        colorScheme: ColorScheme.fromSeed(seedColor: primaryColor),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: navyColor,
          foregroundColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: Color(0xFFE1E8EF)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: primaryColor, width: 1.5),
          ),
        ),
      ),
      home: const LoginPage(),
    );
  }
}

// ================= LOGIN =================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final loginController = TextEditingController();
  final passwordController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  bool obscurePassword = true;
  bool isConnecting = false;

  @override
  void dispose() {
    loginController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    if (isConnecting || !formKey.currentState!.validate()) return;

    setState(() => isConnecting = true);

    try {
      final response = await ApiService.login(
        username: loginController.text.trim(),
        password: passwordController.text,
      );

      final user = response['user'];
      if (user is! Map<String, dynamic>) {
        throw Exception('Le profil utilisateur est absent de la réponse serveur.');
      }

      final role = (user['role'] ?? '').toString().toUpperCase();
      final fullName = (user['full_name'] ?? user['username'] ?? '').toString();
      final isActive = user['is_active'] != false;

      if (!isActive) {
        throw Exception('Ce compte est désactivé. Contactez l’administrateur.');
      }

      if (!['ADMIN', 'CHEF_SERVICE', 'CHEF_SECTEUR', 'TECHNICIEN'].contains(role)) {
        throw Exception('Rôle utilisateur non reconnu par l’application.');
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DashboardPage(
            technician: fullName,
            role: role,
            isAdmin: role == 'ADMIN' || role == 'CHEF_SERVICE',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => isConnecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 700;
            final logoSize = compact ? 112.0 : 132.0;
            final verticalGap = compact ? 8.0 : 12.0;

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 24,
                vertical: compact ? 8 : 14,
              ),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Image.asset(
                        'assets/images/logo_zero_anomalie.png',
                        width: logoSize,
                        height: logoSize,
                        fit: BoxFit.contain,
                      ),
                    ),
                    Column(
                      children: [
                        Text(
                          'ZÉRO ANOMALIE',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: compact ? 23 : 26,
                            fontWeight: FontWeight.bold,
                            color: navyColor,
                          ),
                        ),
                        SizedBox(height: verticalGap / 2),
                        const Text(
                          'Gestion et suivi des anomalies réseau',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Bienvenue !',
                          style: TextStyle(
                            fontSize: compact ? 21 : 24,
                            fontWeight: FontWeight.bold,
                            color: navyColor,
                          ),
                        ),
                        SizedBox(height: verticalGap),
                        const Text('Identifiant'),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: loginController,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            hintText: 'Votre identifiant',
                            prefixIcon: Icon(Icons.person_outline),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 13),
                          ),
                          validator: (value) => value == null || value.trim().isEmpty
                              ? 'Saisissez votre identifiant'
                              : null,
                        ),
                        SizedBox(height: verticalGap),
                        const Text('Mot de passe'),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: passwordController,
                          obscureText: obscurePassword,
                          onFieldSubmitted: (_) => connect(),
                          decoration: InputDecoration(
                            hintText: 'Votre mot de passe',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () =>
                                  setState(() => obscurePassword = !obscurePassword),
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? 'Saisissez votre mot de passe'
                              : null,
                        ),
                        SizedBox(height: compact ? 14 : 18),
                        SizedBox(
                          height: compact ? 49 : 53,
                          child: ElevatedButton(
                            onPressed: isConnecting ? null : connect,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: primaryColor.withValues(alpha: 0.6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: isConnecting
                                ? const SizedBox(
                                    height: 21,
                                    width: 21,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'SE CONNECTER',
                                    style: TextStyle(fontWeight: FontWeight.bold),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      children: [
                        const Text(
                          'Détecter • Signaler • Traiter',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        const Text(
                          'Connexion sécurisée • Accès selon votre profil',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10, color: Colors.blueGrey),
                        ),
                        SizedBox(height: compact ? 3 : 6),
                        Text(
                          '@elayyate-2027',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                            color: navyColor.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ================= DASHBOARD =================

class DashboardPage extends StatefulWidget {
  final String technician;
  final String role;
  final bool isAdmin;

  const DashboardPage({
    super.key,
    required this.technician,
    required this.role,
    this.isAdmin = false,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int selectedIndex = 0;
  List<AnomalyRecord> anomalies = [];
  bool isLoading = true;
  String? loadError;
  bool isDashboardLoading = true;
  String? dashboardLoadError;
  Map<String, dynamic> dashboardStats = {};
  String? selectedStatusFilter;
  final TextEditingController referenceSearchController =
      TextEditingController();

  @override
  void dispose() {
    referenceSearchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadAnomalies();
    loadDashboard();
  }

  Future<void> loadDashboard() async {
    if (!mounted) return;
    setState(() {
      isDashboardLoading = true;
      dashboardLoadError = null;
    });

    try {
      final data = await ApiService.getDashboard();
      if (!mounted) return;
      setState(() {
        dashboardStats = data;
        isDashboardLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        dashboardLoadError = error.toString().replaceFirst('Exception: ', '');
        isDashboardLoading = false;
      });
    }
  }

  Future<void> refreshDashboard() async {
    await Future.wait<void>([loadDashboard(), loadAnomalies()]);
  }

  Future<void> loadAnomalies({String? reference}) async {
    if (!mounted) return;
    setState(() {
      isLoading = true;
      loadError = null;
    });

    try {
      final data = await ApiService.getAnomalies(
        reference: widget.role == 'CHEF_SECTEUR' ? reference : null,
      );
      final loaded = data.map((item) {
        final rawStatus = (item['status'] ?? 'EN_ATTENTE').toString();
        final status = switch (rawStatus) {
          'EN_COURS_DE_TRAITEMENT' => 'En cours',
          'TRAITEE' => 'Traitée',
          _ => 'En attente',
        };

        final createdAt = DateTime.tryParse(
              (item['created_at'] ?? '').toString(),
            )?.toLocal() ??
            DateTime.now();

        final latitude = item['latitude'];
        final longitude = item['longitude'];
        var location = (item['location_address'] ?? '').toString();
        if (location.isEmpty && latitude != null && longitude != null) {
          location = '$latitude, $longitude';
        }

        final sectorName = item['sector_name'] ??
            (item['sector_id'] != null ? 'Secteur #${item['sector_id']}' : 'Secteur non précisé');
        final categoryName = item['category_name'] ??
            item['title'] ??
            item['reference'] ??
            'Anomalie';
        final technicianName = item['technician_name'] ??
            (item['technician_id'] != null
                ? 'Technicien #${item['technician_id']}'
                : 'Technicien');

        final photoItems = ((item['photos'] as List?) ?? [])
            .whereType<Map>()
            .toList();

        return AnomalyRecord(
          id: int.tryParse((item['id'] ?? '').toString()) ?? 0,
          category: categoryName.toString(),
          sector: sectorName.toString(),
          method: (item['declaration_method'] ?? '').toString(),
          description: (item['description'] ?? '').toString(),
          location: location,
          createdAt: createdAt,
          technician: technicianName.toString(),
          photos: <XFile>[],
          photoIds: photoItems
              .map((photo) => int.tryParse(photo['id']?.toString() ?? ''))
              .whereType<int>()
              .toList(),
          photoTypes: photoItems
              .map((photo) => (photo['photo_type'] ?? 'AVANT').toString().toUpperCase())
              .toList(),
          status: status,
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        anomalies = loaded;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loadError = error.toString().replaceFirst('Exception: ', '');
        isLoading = false;
      });
    }
  }

  List<AnomalyRecord> get visibleAnomalies {
    final filter = selectedStatusFilter;
    if (filter == null) return anomalies;
    return anomalies.where((item) => item.status == filter).toList();
  }

  void openAnomaliesWithFilter(String? status) {
    setState(() {
      selectedStatusFilter = status;
      selectedIndex = 1;
    });
  }

  Future<void> logout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter de votre compte ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.logout),
            label: const Text('Se déconnecter'),
          ),
        ],
      ),
    );

    if (shouldLogout != true || !mounted) return;

    await ApiService.logout();
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  Future<void> openNewAnomaly() async {
    final result = await Navigator.push<AnomalyRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => NewAnomalyPage(technician: widget.technician),
      ),
    );

    if (result != null && mounted) {
      await refreshDashboard();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Déclaration enregistrée avec succès.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canExport =
        widget.role == 'ADMIN' || widget.role == 'CHEF_SERVICE' || widget.role == 'CHEF_SECTEUR';

    final pages = <Widget>[
      dashboardContent(),
      AnomaliesPage(
        anomalies: visibleAnomalies,
        isAdmin: widget.role == 'ADMIN',
        role: widget.role,
        referenceSearchController: referenceSearchController,
        onSearch: (reference) => loadAnomalies(reference: reference),
        onUpdated: refreshDashboard,
        isLoading: isLoading,
        loadError: loadError,
        onRefresh: () => loadAnomalies(
          reference: widget.role == 'CHEF_SECTEUR'
              ? referenceSearchController.text
              : null,
        ),
        statusFilter: selectedStatusFilter,
        onClearFilter: () => setState(() => selectedStatusFilter = null),
      ),
      const ChallengePage(),
    ];

    if (canExport) {
      pages.add(const ReportsPage());
    }

    if (widget.role == 'ADMIN') {
      pages.add(UsersPage(
        canCreateUsers: widget.role == 'ADMIN',
      ));
    }

    pages.add(
      ProfilePage(
        technician: widget.technician,
        role: widget.role,
        onLogout: logout,
      ),
    );

    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Accueil',
      ),
      const NavigationDestination(
        icon: Icon(Icons.list_alt_outlined),
        label: 'Anomalies',
      ),
      const NavigationDestination(
        icon: Icon(Icons.emoji_events_outlined),
        selectedIcon: Icon(Icons.emoji_events),
        label: 'Challenge',
      ),
    ];

    if (canExport) {
      destinations.add(
        const NavigationDestination(
          icon: Icon(Icons.assessment_outlined),
          selectedIcon: Icon(Icons.assessment),
          label: 'Rapports',
        ),
      );
    }

    if (widget.role == 'ADMIN') {
      destinations.add(
        const NavigationDestination(
          icon: Icon(Icons.manage_accounts_outlined),
          selectedIcon: Icon(Icons.manage_accounts),
          label: 'Utilisateurs',
        ),
      );
    }

    destinations.add(
      const NavigationDestination(
        icon: Icon(Icons.person_outline),
        label: 'Profil',
      ),
    );

    return Scaffold(
      body: pages[selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
            if (index == 1) selectedStatusFilter = null;
          });
          if (index == 1) {
            loadAnomalies(
              reference: widget.role == 'CHEF_SECTEUR'
                  ? referenceSearchController.text
                  : null,
            );
          }
        },
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFD9F0F1),
        destinations: destinations,
      ),
    );
  }

  Widget dashboardContent() {
    final byStatus = dashboardStats['by_status'] is Map
        ? Map<String, dynamic>.from(dashboardStats['by_status'] as Map)
        : <String, dynamic>{};

    int asInt(dynamic value) => int.tryParse(value?.toString() ?? '') ?? 0;
    double asDouble(dynamic value) =>
        double.tryParse(value?.toString() ?? '') ?? 0.0;

    final pending = asInt(byStatus['EN_ATTENTE']);
    final inProgress = asInt(byStatus['EN_COURS_DE_TRAITEMENT']);
    final treated = asInt(byStatus['TRAITEE']);
    final total = asInt(dashboardStats['total']);
    final treatmentRate = asDouble(dashboardStats['treatment_rate']);

    final sectorEntries = ((dashboardStats['by_sector'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => MapEntry(
              (item['sector_name'] ?? 'Secteur non précisé').toString(),
              asInt(item['count']),
            ))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxSectorCount = sectorEntries.isEmpty
        ? 1
        : sectorEntries.first.value;

    final categoryEntries = ((dashboardStats['by_category'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => MapEntry(
              (item['category_name'] ?? 'Autre').toString(),
              asInt(item['count']),
            ))
        .toList();
    final maxCategoryCount = categoryEntries.isEmpty
        ? 1
        : categoryEntries.map((entry) => entry.value).reduce((a, b) => a > b ? a : b);

    // N'afficher que les déclarations des 7 derniers jours (aujourd'hui inclus).
    // L'API fournit les 30 derniers jours : on filtre ici sans modifier le backend.
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);
    final firstDayOfPeriod = todayStart.subtract(const Duration(days: 6));

    final evolution = ((dashboardStats['evolution_30_days'] as List?) ?? [])
        .whereType<Map>()
        .where((item) {
          final parsedDate = DateTime.tryParse((item['date'] ?? '').toString());
          if (parsedDate == null) return false;
          final localDate = parsedDate.toLocal();
          final day = DateTime(localDate.year, localDate.month, localDate.day);
          return !day.isBefore(firstDayOfPeriod) && !day.isAfter(todayStart);
        })
        .toList()
      ..sort((a, b) {
        final dateA = DateTime.tryParse((a['date'] ?? '').toString()) ?? DateTime(1970);
        final dateB = DateTime.tryParse((b['date'] ?? '').toString()) ?? DateTime(1970);
        return dateA.compareTo(dateB);
      });

    final maxEvolutionCount = evolution.fold<int>(1, (maximum, item) {
      final count = asInt(item['count']);
      return count > maximum ? count : maximum;
    });

    final roleLabel = switch (widget.role) {
      'ADMIN' => 'Administrateur • Tous les secteurs',
      'CHEF_SERVICE' => 'Chef de service • Tous les secteurs',
      'CHEF_SECTEUR' => 'Chef de secteur • AGADIR, INZEGANE, AIT MELLOUL',
     _     => 'Technicien • Mes déclarations',
   };

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: refreshDashboard,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: navyColor,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  padding: const EdgeInsets.all(5),
                  child: Image.asset(
                    'assets/images/logo_zero_anomalie.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ZÉRO ANOMALIE',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          color: navyColor,
                          letterSpacing: 0.3,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Tableau de bord',
                        style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Actualiser',
                  onPressed: isDashboardLoading ? null : refreshDashboard,
                  icon: const Icon(Icons.refresh_rounded, color: primaryColor),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(21),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF102A43), Color(0xFF176078)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: navyColor.withValues(alpha: 0.15),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bonjour,',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    widget.technician,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      roleLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Vue générale',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: navyColor,
                    ),
                  ),
                ),
                if (!isDashboardLoading)
                  Text(
                    '$total anomalie${total > 1 ? 's' : ''}',
                    style: const TextStyle(
                      color: Colors.blueGrey,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 13),
            if (isDashboardLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 35),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (dashboardLoadError != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.red.shade100),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_off_outlined, color: Colors.red),
                    const SizedBox(height: 8),
                    Text(
                      dashboardLoadError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.red.shade800, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: refreshDashboard,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            ] else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final cardWidth = (constraints.maxWidth - 12) / 2;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: cardWidth,
                        child: statCard(
                          'Total déclarées', '$total',
                          Icons.assignment_outlined, const Color(0xFF087E8B),
                          const Color(0xFFE7F5F5),
                          onTap: () => openAnomaliesWithFilter(null),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: statCard(
                          'En attente', '$pending',
                          Icons.hourglass_empty_rounded, const Color(0xFFD97706),
                          const Color(0xFFFFF4E5),
                          onTap: () => openAnomaliesWithFilter('En attente'),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: statCard(
                          'En cours', '$inProgress',
                          Icons.autorenew_rounded, const Color(0xFF3975C6),
                          const Color(0xFFECF3FF),
                          onTap: () => openAnomaliesWithFilter('En cours'),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: statCard(
                          'Traitées', '$treated',
                          Icons.check_circle_outline_rounded, const Color(0xFF25945C),
                          const Color(0xFFE9F7EF),
                          onTap: () => openAnomaliesWithFilter('Traitée'),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE8EEF3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Taux de traitement',
                          style: TextStyle(
                            color: navyColor,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${treatmentRate.toStringAsFixed(1)} %',
                          style: const TextStyle(
                            color: Color(0xFF16834B),
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : treatmentRate / 100,
                        minHeight: 10,
                        backgroundColor: const Color(0xFFE8EEF3),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFF25945C),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$treated anomalie${treated > 1 ? 's' : ''} traitée${treated > 1 ? 's' : ''} sur $total',
                      style: const TextStyle(
                        color: Colors.blueGrey,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE8EEF3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.location_city_outlined,
                            color: primaryColor, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Répartition par secteur',
                          style: TextStyle(
                            color: navyColor,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (sectorEntries.isEmpty)
                      const Text(
                        'Aucune donnée disponible pour le moment.',
                        style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                      )
                    else
                      ...sectorEntries.map((entry) {
                        final ratio = entry.value / maxSectorCount;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      entry.key,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: navyColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${entry.value}',
                                    style: const TextStyle(
                                      color: navyColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  backgroundColor: const Color(0xFFEAF0F5),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    Color(0xFF3285D5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
              if (categoryEntries.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE8EEF3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Répartition par catégorie',
                        style: TextStyle(
                          color: navyColor,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 15),
                      ...categoryEntries.map((entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        entry.key,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: navyColor),
                                      ),
                                    ),
                                    Text('${entry.value}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: LinearProgressIndicator(
                                    value: entry.value / maxCategoryCount,
                                    minHeight: 7,
                                    backgroundColor: const Color(0xFFEAF0F5),
                                    valueColor: const AlwaysStoppedAnimation<Color>(primaryColor),
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),
              ],
              if (evolution.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE8EEF3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Évolution des déclarations (7 derniers jours)',
                        style: TextStyle(color: navyColor, fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      ...evolution.map((item) {
                        final count = asInt(item['count']);
                        final date = DateTime.tryParse((item['date'] ?? '').toString());
                        final label = date == null ? (item['date'] ?? '').toString() : DateFormat('dd/MM').format(date);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Row(
                            children: [
                              SizedBox(width: 48, child: Text(label, style: const TextStyle(fontSize: 10, color: Colors.blueGrey))),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: LinearProgressIndicator(
                                    value: count / maxEvolutionCount,
                                    minHeight: 7,
                                    backgroundColor: const Color(0xFFEAF0F5),
                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF3285D5)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(width: 22, child: Text('$count', textAlign: TextAlign.end, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 22),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: openNewAnomaly,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(19),
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.18),
                      blurRadius: 13,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.white24,
                      radius: 25,
                      child: Icon(
                        Icons.camera_alt_outlined,
                        color: Colors.white,
                        size: 27,
                      ),
                    ),
                    SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NOUVELLE ANOMALIE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 5),
                          Text(
                            'Photographier et déclarer',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios,
                        color: Colors.white, size: 17),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Center(
              child: Text(
                'ZÉRO ANOMALIE • Détecter • Signaler • Traiter',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Colors.blueGrey),
              ),
            ),
            const SizedBox(height: 5),
            const Center(
              child: Text(
                '@elayyate-2027',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.blueGrey,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget statCard(
    String title,
    String number,
    IconData icon,
    Color color,
    Color background, {
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFE8EEF3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(height: 13),
              Text(
                number,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.blueGrey,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

// ================= FORMULAIRE DE DECLARATION =================

class NewAnomalyPage extends StatefulWidget {
  final String technician;

  const NewAnomalyPage({super.key, required this.technician});

  @override
  State<NewAnomalyPage> createState() => _NewAnomalyPageState();
}

class _NewAnomalyPageState extends State<NewAnomalyPage> {
  final formKey = GlobalKey<FormState>();
  final descriptionController = TextEditingController();
  final otherCategoryController = TextEditingController();
  final locationController = TextEditingController();
  final ImagePicker picker = ImagePicker();

  List<Map<String, dynamic>> availableCategories = [];
  List<Map<String, dynamic>> availableSectors = [];
  bool isLoadingOptions = true;
  bool isSubmitting = false;
  String? optionsError;

  String _optionLabel(Map<String, dynamic> item) {
    return (item['name'] ??
            item['category_name'] ??
            item['sector_name'] ??
            item['label'] ??
            item['title'] ??
            item['nom'] ??
            '')
        .toString();
  }

  int? _optionId(List<Map<String, dynamic>> options, String? label) {
    if (label == null) return null;
    for (final option in options) {
      if (_optionLabel(option) == label) {
        final value = option['id'];
        if (value is int) return value;
        return int.tryParse(value?.toString() ?? '');
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    loadFormOptions();
  }

  Future<void> loadFormOptions() async {
    try {
      final results = await Future.wait([
        ApiService.getCategories(),
        ApiService.getSectors(),
      ]);
      if (!mounted) return;
      setState(() {
        availableCategories = results[0];
        availableSectors = results[1];
        isLoadingOptions = false;
        optionsError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        isLoadingOptions = false;
        optionsError = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String? selectedCategory;
  String? selectedSector;
  String declarationMethod = 'Sur place';
  final List<XFile> photos = [];
  bool isGettingLocation = false;
  DateTime declarationDate = DateTime.now();

  @override
  void dispose() {
    descriptionController.dispose();
    otherCategoryController.dispose();
    locationController.dispose();
    super.dispose();
  }

  Future<void> getCurrentLocation() async {
    setState(() => isGettingLocation = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showMessage(
          'La localisation est désactivée. Activez le GPS de votre appareil.',
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _showMessage('Autorisation GPS refusée.');
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        _showMessage(
          'Autorisation GPS refusée définitivement. Activez-la dans les paramètres Android.',
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      locationController.text =
          '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
      _showMessage('Position GPS récupérée.');
    } catch (e) {
      _showMessage('Impossible de récupérer la position GPS : $e');
    } finally {
      if (mounted) setState(() => isGettingLocation = false);
    }
  }

  Future<void> addCameraPhoto() async {
    try {
      final photo = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1800,
      );
      if (photo != null && mounted) {
        setState(() => photos.add(photo));
      }
    } catch (e) {
      _showMessage('Impossible d’ouvrir la caméra : $e');
    }
  }

  Future<void> addGalleryPhotos() async {
    try {
      final selected = await picker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1800,
      );
      if (selected.isNotEmpty && mounted) {
        setState(() => photos.addAll(selected));
      }
    } catch (e) {
      _showMessage('Impossible d’ouvrir la galerie : $e');
    }
  }

  void removePhoto(int index) {
    setState(() => photos.removeAt(index));
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> submitDeclaration() async {
    if (isSubmitting) return;

    if (!formKey.currentState!.validate()) return;

    if (photos.isEmpty) {
      _showMessage('Ajoutez au moins une photo de l’anomalie.');
      return;
    }

    final sectorId = _optionId(availableSectors, selectedSector);
    final categoryId = _optionId(availableCategories, selectedCategory);

    if (sectorId == null) {
      _showMessage('Secteur introuvable dans la base de données. Actualisez les listes.');
      return;
    }

    if (categoryId == null) {
      _showMessage('Catégorie introuvable dans la base de données. Actualisez les listes.');
      return;
    }

    final category = selectedCategory == 'Autre'
        ? otherCategoryController.text.trim()
        : selectedCategory!;


    final rawLocation = locationController.text.trim();
    String? latitude;
    String? longitude;
    String? locationAddress = rawLocation;

    final gpsCoordinates = extractGpsCoordinates(rawLocation);

    if (gpsCoordinates != null) {
      latitude = gpsCoordinates.latitude.toStringAsFixed(6);
      longitude = gpsCoordinates.longitude.toStringAsFixed(6);
      locationAddress = null;
    }
// Si ce sont des coordonnées GPS, on extrait latitude/longitude.
// Sinon, on conserve le texte ou le lien Google Maps dans locationAddress.


    setState(() => isSubmitting = true);

    try {
      await ApiService.createAnomaly(
        sectorId: sectorId,
        categoryId: categoryId,
        title: category,
        description: descriptionController.text.trim(),
        declarationMethod: declarationMethod == 'Sur place'
            ? 'SUR_PLACE'
            : 'PHOTO_RECUE',
        photos: List<XFile>.from(photos),
        latitude: latitude,
        longitude: longitude,
        locationAddress: locationAddress,
      );

      if (!mounted) return;

      final record = AnomalyRecord(
        id: 0,
        category: category,
        sector: selectedSector!,
        method: declarationMethod,
        description: descriptionController.text.trim(),
        location: rawLocation,
        createdAt: declarationDate,
        technician: widget.technician,
        photos: List<XFile>.from(photos),
      );

      Navigator.pop(context, record);
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      _showMessage('Échec de l’enregistrement : $message');
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle anomalie')),
      body: SafeArea(
        child: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: const Color(0xFFE5F3F4),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: primaryColor),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Déclaration effectuée par ${widget.technician}',
                        style: const TextStyle(
                          color: navyColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const SectionTitle(
                title: '1. Mode de déclaration',
                subtitle: 'Précisez comment l’anomalie a été constatée.',
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: [
                  ChoiceChip(
                    label: const Text('Sur place'),
                    avatar: const Icon(Icons.location_on_outlined, size: 18),
                    selected: declarationMethod == 'Sur place',
                    onSelected: (_) =>
                        setState(() => declarationMethod = 'Sur place'),
                  ),
                  ChoiceChip(
                    label: const Text('Photo reçue'),
                    avatar: const Icon(Icons.photo_outlined, size: 18),
                    selected: declarationMethod == 'Photo reçue',
                    onSelected: (_) =>
                        setState(() => declarationMethod = 'Photo reçue'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const SectionTitle(
                title: '2. Catégorie',
                subtitle: 'Sélectionnez le type d’équipement ou de problème.',
              ),
              const SizedBox(height: 10),
              if (isLoadingOptions)
                const Center(child: CircularProgressIndicator())
              else if (optionsError != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(optionsError!, style: const TextStyle(color: Colors.red)),
                    TextButton.icon(
                      onPressed: loadFormOptions,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Recharger les catégories et secteurs'),
                    ),
                  ],
                )
              else
                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.category_outlined),
                    hintText: 'Choisir une catégorie',
                  ),
                  items: availableCategories
                      .map((item) => _optionLabel(item))
                      .where((label) => label.isNotEmpty)
                      .toSet()
                      .map(
                        (label) => DropdownMenuItem(
                          value: label,
                          child: Text(label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => selectedCategory = value),
                  validator: (value) =>
                      value == null ? 'Sélectionnez une catégorie.' : null,
                ),
              if (selectedCategory == 'Autre') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: otherCategoryController,
                  decoration: const InputDecoration(
                    labelText: 'Précisez la catégorie',
                    prefixIcon: Icon(Icons.edit_outlined),
                  ),
                  validator: (value) {
                    if (selectedCategory == 'Autre' &&
                        (value == null || value.trim().isEmpty)) {
                      return 'Veuillez préciser la catégorie.';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 24),
              const SectionTitle(
                title: '3. Secteur',
                subtitle: 'Sélectionnez le secteur géographique concerné.',
              ),
              const SizedBox(height: 10),
              if (isLoadingOptions)
                const Center(child: CircularProgressIndicator())
              else
                DropdownButtonFormField<String>(
                  value: selectedSector,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.location_city_outlined),
                    hintText: 'Choisir un secteur',
                  ),
                  items: availableSectors
                      .map((item) => _optionLabel(item))
                      .where((label) => label.isNotEmpty)
                      .toSet()
                      .map(
                        (label) => DropdownMenuItem(
                          value: label,
                          child: Text(label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => selectedSector = value),
                  validator: (value) =>
                      value == null ? 'Sélectionnez un secteur.' : null,
                ),
              const SizedBox(height: 24),
              const SectionTitle(
                title: '4. Photos de l’anomalie',
                subtitle: 'Ajoutez une ou plusieurs photos depuis la caméra ou la galerie.',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: addCameraPhoto,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Caméra'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: addGalleryPhotos,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galerie'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (photos.isEmpty)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE1E8EF)),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.add_a_photo_outlined,
                        size: 36,
                        color: Colors.blueGrey,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Aucune photo ajoutée',
                        style: TextStyle(color: Colors.blueGrey),
                      ),
                    ],
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: photos.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 9,
                    mainAxisSpacing: 9,
                  ),
                  itemBuilder: (context, index) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => Dialog(
                              child: InteractiveViewer(
                                child: Image.file(File(photos[index].path)),
                              ),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(photos[index].path),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: InkWell(
                            onTap: () => removePhoto(index),
                            child: const CircleAvatar(
                              radius: 13,
                              backgroundColor: Colors.black87,
                              child: Icon(
                                Icons.close,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 24),
              const SectionTitle(
                title: '5. Localisation',
                subtitle: 'Récupérez le GPS sur place ou saisissez les coordonnées reçues.',
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: isGettingLocation ? null : getCurrentLocation,
                  icon: isGettingLocation
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.my_location),
                  label: Text(
                    isGettingLocation
                        ? 'Récupération du GPS...'
                        : 'Récupérer ma position GPS',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: locationController,
                minLines: 1,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Coordonnées GPS ou lien Google Maps',
                  hintText: 'Coordonnées : 30.563773, -9.766500 ou lien Google Maps',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Indiquez la localisation ou les coordonnées.'
                    : null,
              ),
              const SizedBox(height: 24),
              const SectionTitle(
                title: '6. Description',
                subtitle: 'Décrivez clairement l’anomalie constatée.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descriptionController,
                minLines: 4,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText:
                      'Décrivez le problème, son état et les détails utiles...',
                  alignLabelWithHint: true,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Saisissez une description.'
                    : null,
              ),
              const SizedBox(height: 24),
              const SectionTitle(
                title: '7. Informations de déclaration',
                subtitle: 'La date, l’heure et le technicien sont renseignés automatiquement.',
              ),
              const SizedBox(height: 10),
              InfoLine(
                icon: Icons.calendar_today_outlined,
                label: 'Date et heure',
                value: DateFormat('dd/MM/yyyy à HH:mm').format(declarationDate),
              ),
              InfoLine(
                icon: Icons.person_outline,
                label: 'Technicien',
                value: widget.technician,
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: isSubmitting || isLoadingOptions || optionsError != null
                      ? null
                      : submitDeclaration,
                  icon: isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(
                    isSubmitting
                        ? 'ENREGISTREMENT EN COURS...'
                        : 'ENREGISTRER LA DÉCLARATION',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: navyColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= LISTE DES ANOMALIES =================

class AnomaliesPage extends StatelessWidget {
  final List<AnomalyRecord> anomalies;
  final bool isAdmin;
  final String role;
  final Future<void> Function() onUpdated;
  final bool isLoading;
  final String? loadError;
  final Future<void> Function() onRefresh;
  final String? statusFilter;
  final VoidCallback? onClearFilter;
  final TextEditingController referenceSearchController;
  final ValueChanged<String> onSearch;

  const AnomaliesPage({
    super.key,
    required this.anomalies,
    required this.onRefresh,
    required this.referenceSearchController,
    required this.onSearch,
    this.isAdmin = false,
    this.role = 'TECHNICIEN',
    required this.onUpdated,
    this.isLoading = false,
    this.loadError,
    this.statusFilter,
    this.onClearFilter,
  });

  @override
  Widget build(BuildContext context) {
    final canSearchByReference = role == 'CHEF_SECTEUR';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          statusFilter == null
              ? (isAdmin ? 'Toutes les anomalies' : 'Anomalies accessibles')
              : 'Anomalies • $statusFilter',
        ),
        actions: [
          if (statusFilter != null)
            IconButton(
              onPressed: onClearFilter,
              icon: const Icon(Icons.filter_alt_off),
              tooltip: 'Afficher toutes les anomalies',
            ),
          IconButton(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: Column(
        children: [
          if (canSearchByReference)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: TextField(
                controller: referenceSearchController,
                textInputAction: TextInputAction.search,
                onSubmitted: onSearch,
                decoration: InputDecoration(
                  hintText: 'Rechercher par référence',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Rechercher',
                    onPressed: () => onSearch(referenceSearchController.text),
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: isLoading
                  ? ListView(
                      children: const [
                        SizedBox(height: 180),
                        Center(child: CircularProgressIndicator()),
                      ],
                    )
                  : loadError != null
                      ? ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            const SizedBox(height: 100),
                            const Icon(Icons.cloud_off_outlined,
                                size: 55, color: Colors.red),
                            const SizedBox(height: 15),
                            Center(child: Text(loadError!)),
                            const SizedBox(height: 15),
                            Center(
                              child: ElevatedButton.icon(
                                onPressed: onRefresh,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Réessayer'),
                              ),
                            ),
                          ],
                        )
                      : anomalies.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 120),
                                EmptyState(
                                  icon: Icons.assignment_outlined,
                                  title: 'Aucune anomalie',
                                  message: statusFilter == null
                                      ? (canSearchByReference &&
                                              referenceSearchController.text
                                                  .trim()
                                                  .isNotEmpty
                                          ? 'Aucune anomalie trouvée pour cette référence.'
                                          : 'Aucune déclaration accessible pour le moment.')
                                      : 'Aucune anomalie avec le statut « $statusFilter ».',
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: anomalies.length,
                              itemBuilder: (context, index) => AnomalyTile(
                                item: anomalies[index],
                                role: role,
                                onUpdated: onUpdated,
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }
}

class AnomalyTile extends StatelessWidget {
  final AnomalyRecord item;
  final String role;
  final Future<void> Function() onUpdated;

  const AnomalyTile({
    super.key,
    required this.item,
    required this.role,
    required this.onUpdated,
  });

  Future<void> _confirmDelete(BuildContext context) async {
    if (role != 'ADMIN') return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer l’anomalie ?'),
        content: const Text(
          'Cette action supprimera définitivement l’anomalie, son historique et ses photos. Continuer ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ApiService.deleteAnomaly(item.id);
      await onUpdated();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anomalie supprimée avec succès.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = item.status == 'Traitée'
        ? const Color(0xFF25945C)
        : item.status == 'En cours'
            ? const Color(0xFF3975C6)
            : const Color(0xFFD97706);

    // Alerte pour toute anomalie non traitée depuis plus de 48 heures.
    final isOverdue = item.status != 'Traitée' &&
        DateTime.now().difference(item.createdAt) > const Duration(hours: 48);

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 11),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: item.photoIds.isNotEmpty
            ? RemotePhotoThumbnail(photoId: item.photoIds.first, size: 52)
            : item.photos.isNotEmpty
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(item.photos.first.path),
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                    ),
                  )
                : const CircleAvatar(child: Icon(Icons.warning_amber)),
        title: Text(
          item.category,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '${item.sector} • ${item.description}\n${DateFormat('dd/MM/yyyy HH:mm').format(item.createdAt)} • ${item.photoIds.length + item.photos.length} photo(s)',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isOverdue)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: 'Attention : anomalie non traitée depuis plus de 48 heures',
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.red,
                    size: 23,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                item.status,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (role == 'ADMIN')
              IconButton(
                tooltip: 'Supprimer cette anomalie',
                visualDensity: VisualDensity.compact,
                onPressed: () => _confirmDelete(context),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
              ),
          ],
        ),
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => AnomalyDetailsSheet(
            item: item,
            role: role,
            onUpdated: onUpdated,
          ),
        ),
      ),
    );
  }
}

class AnomalyDetailsSheet extends StatefulWidget {
  final AnomalyRecord item;
  final String role;
  final Future<void> Function() onUpdated;

  const AnomalyDetailsSheet({
    super.key,
    required this.item,
    required this.role,
    required this.onUpdated,
  });

  @override
  State<AnomalyDetailsSheet> createState() => _AnomalyDetailsSheetState();
}

class _AnomalyDetailsSheetState extends State<AnomalyDetailsSheet> {
  late Future<Map<String, dynamic>> _detailFuture;

  @override
  void initState() {
    super.initState();
    _detailFuture = ApiService.getAnomalyDetail(widget.item.id);
  }

  Future<void> _refreshEmailHistory() async {
    if (!mounted) return;

    final future = ApiService.getAnomalyDetail(widget.item.id);
    setState(() {
      _detailFuture = future;
    });

    // FutureBuilder affiche lui-même l'erreur éventuelle.
    try {
      await future;
    } catch (_) {
      // L'historique reste affiché comme indisponible dans FutureBuilder.
    }
  }

  Widget _buildEmailHistory() {
    return FutureBuilder<Map<String, dynamic>>(
      future: _detailFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return const Text(
            'Impossible de récupérer l’historique des e-mails.',
            style: TextStyle(color: Colors.red, fontSize: 12),
          );
        }

        final details = snapshot.data ?? <String, dynamic>{};
        final rawHistory = details['email_history'];
        final emailHistory = rawHistory is List
            ? rawHistory
                .whereType<Map>()
                .map((entry) => Map<String, dynamic>.from(entry))
                .toList()
            : <Map<String, dynamic>>[];

        if (emailHistory.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F7FB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE1E8EF)),
            ),
            child: const Row(
              children: [
                Icon(Icons.mark_email_unread_outlined, color: Colors.blueGrey),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Non envoyé',
                    style: TextStyle(
                      color: Colors.blueGrey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          children: emailHistory.map((entry) {
            final status = (entry['status'] ?? '').toString().toUpperCase();
            final isSent = status == 'SENT';
            final attemptedAt = (entry['sent_at'] ?? entry['attempted_at'] ?? '')
                .toString();
            final parsedDate = DateTime.tryParse(attemptedAt)?.toLocal();
            final dateLabel = parsedDate == null
                ? 'Date indisponible'
                : DateFormat('dd/MM/yyyy HH:mm:ss').format(parsedDate);
            final rawRecipients = entry['recipients'];
            final recipients = rawRecipients is List
                ? rawRecipients.map((value) => value.toString()).join(', ')
                : 'Destinataires non renseignés';
            final sender = (entry['user_name'] ?? '').toString().trim();
            final errorMessage = (entry['error_message'] ?? '').toString().trim();

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSent
                      ? const Color(0xFFBFE5CF)
                      : const Color(0xFFF2C5C5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isSent ? Icons.check_circle_outline : Icons.error_outline,
                        color: isSent ? Colors.green.shade700 : Colors.red.shade700,
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isSent ? 'Envoyé' : 'Échec de l’envoi',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isSent ? Colors.green.shade700 : Colors.red.shade700,
                          ),
                        ),
                      ),
                      Text(
                        dateLabel,
                        style: const TextStyle(
                          color: Colors.blueGrey,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Destinataires : $recipients',
                    style: const TextStyle(fontSize: 12),
                  ),
                  if (sender.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Envoyé par : $sender',
                      style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                    ),
                  ],
                  if (!isSent && errorMessage.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Motif : $errorMessage',
                      style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final role = widget.role;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.category,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: navyColor,
                ),
              ),
              const SizedBox(height: 12),
              Text(item.description),
              const SizedBox(height: 12),
              InfoLine(
                icon: Icons.location_city_outlined,
                label: 'Secteur',
                value: item.sector,
              ),
              InfoLine(
                icon: Icons.location_on_outlined,
                label: 'Localisation',
                value: item.location,
              ),
              InfoLine(
                icon: Icons.person_outline,
                label: 'Technicien',
                value: item.technician,
              ),
              InfoLine(
                icon: Icons.calendar_today_outlined,
                label: 'Date',
                value: DateFormat('dd/MM/yyyy HH:mm').format(item.createdAt),
              ),
              InfoLine(
                icon: Icons.assignment_outlined,
                label: 'Mode',
                value: item.method,
              ),
              const SizedBox(height: 12),
              const Text(
                'Photos de l’anomalie',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 10),
              if (item.photoIds.isEmpty && item.photos.isEmpty)
                const Text('Aucune photo disponible.')
              else ...[
                _buildAnomalyPhotoGroup(context, item, 'AVANT'),
                const SizedBox(height: 14),
                _buildAnomalyPhotoGroup(context, item, 'APRES'),
              ],
              const SizedBox(height: 18),
              const Text(
                'Historique des e-mails',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 10),
              _buildEmailHistory(),
              const SizedBox(height: 18),
              if (role == 'ADMIN' || role == 'CHEF_SERVICE' || role == 'CHEF_SECTEUR')
                TreatmentActions(
                  anomaly: item,
                  role: role,
                  onUpdated: widget.onUpdated,
                  onEmailSent: _refreshEmailHistory,
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fermer'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _buildAnomalyPhotoGroup(
  BuildContext context,
  AnomalyRecord item,
  String photoType,
) {
  final indices = <int>[];
  for (var i = 0; i < item.photoIds.length; i++) {
    final type = i < item.photoTypes.length
        ? item.photoTypes[i].toUpperCase()
        : 'AVANT';
    if (type == photoType) indices.add(i);
  }

  final localPhotos = photoType == 'AVANT' ? item.photos : <XFile>[];
  final count = indices.length + localPhotos.length;
  final label = photoType == 'AVANT' ? 'AVANT TRAITEMENT' : 'APRÈS TRAITEMENT';

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$label ($count)',
        style: const TextStyle(
          color: navyColor,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
      const SizedBox(height: 8),
      if (count == 0)
        const Text(
          'Aucune photo disponible.',
          style: TextStyle(color: Colors.blueGrey, fontSize: 12),
        )
      else
        SizedBox(
          height: 105,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: count,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              if (index < indices.length) {
                return RemotePhotoThumbnail(
                  photoId: item.photoIds[indices[index]],
                  size: 105,
                );
              }

              final localIndex = index - indices.length;
              final file = File(localPhotos[localIndex].path);
              return GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => Dialog(
                    backgroundColor: Colors.black,
                    insetPadding: const EdgeInsets.all(12),
                    child: Stack(
                      children: [
                        InteractiveViewer(
                          minScale: 0.5,
                          maxScale: 5,
                          child: Image.file(file, fit: BoxFit.contain),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: IconButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            icon: const Icon(Icons.close, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(file, width: 105, fit: BoxFit.cover),
                ),
              );
            },
          ),
        ),
    ],
  );
}


class TreatmentActions extends StatefulWidget {
  final AnomalyRecord anomaly;
  final String role;
  final Future<void> Function() onUpdated;
  final Future<void> Function()? onEmailSent;

  const TreatmentActions({
    super.key,
    required this.anomaly,
    required this.role,
    required this.onUpdated,
    this.onEmailSent,
  });

  @override
  State<TreatmentActions> createState() => _TreatmentActionsState();
}

class _TreatmentActionsState extends State<TreatmentActions> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _commentController = TextEditingController();
  bool _isSaving = false;
  List<XFile> _afterPhotos = [];

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _takeAfterPhoto() async {
    try {
      if (_afterPhotos.length >= 10) {
        _showMessage('Maximum 10 photos après traitement.', isError: true);
        return;
      }
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1800,
      );
      if (!mounted || photo == null) return;
      setState(() => _afterPhotos = [..._afterPhotos, photo]);
    } catch (error) {
      _showMessage('Impossible d’ouvrir la caméra : $error', isError: true);
    }
  }

  Future<void> _pickAfterPhotos() async {
    try {
      final remaining = 10 - _afterPhotos.length;
      if (remaining <= 0) {
        _showMessage('Maximum 10 photos après traitement.', isError: true);
        return;
      }
      final selected = await _picker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1800,
      );
      if (!mounted || selected.isEmpty) return;
      setState(() {
        _afterPhotos = [..._afterPhotos, ...selected].take(10).toList();
      });
      if (selected.length > remaining) {
        _showMessage('Maximum 10 photos après traitement.');
      }
    } catch (error) {
      _showMessage('Impossible d’ouvrir la galerie : $error', isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  Future<void> _sendManualEmail() async {
    if (_isSaving) return;

    final recipientsController = TextEditingController();
    final shouldSend = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Envoyer l’anomalie par e-mail'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Saisissez une ou plusieurs adresses e-mail. Séparez-les par une virgule ou un point-virgule.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: recipientsController,
              keyboardType: TextInputType.emailAddress,
              minLines: 2,
              maxLines: 4,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Destinataires',
                hintText: 'exemple@iam.ma, autre@iam.ma',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.send),
            label: const Text('Envoyer'),
          ),
        ],
      ),
    );

    if (shouldSend != true || !mounted) {
      recipientsController.dispose();
      return;
    }

    final recipients = recipientsController.text
        .split(RegExp(r'[,;\n]+'))
        .map((address) => address.trim())
        .where((address) => address.isNotEmpty)
        .toSet()
        .toList();
    recipientsController.dispose();

    if (recipients.isEmpty) {
      _showMessage('Saisissez au moins une adresse e-mail.', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final message = await ApiService.sendManualAnomalyEmail(
        anomalyId: widget.anomaly.id,
        recipients: recipients,
      );
      if (!mounted) return;
      _showMessage(message);
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) {
        final onEmailSent = widget.onEmailSent;
        if (onEmailSent != null) {
          await onEmailSent();
        }
      }
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _updateStatus({
    required String newStatus,
    required String successMessage,
  }) async {
    if (_isSaving) return;

    if (newStatus == 'TRAITEE' && _afterPhotos.isEmpty) {
      _showMessage(
        'Ajoutez au moins une photo après traitement avant la clôture.',
        isError: true,
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ApiService.updateAnomalyStatus(
        anomalyId: widget.anomaly.id,
        newStatus: newStatus,
        comment: _commentController.text.trim(),
        photos: newStatus == 'TRAITEE' ? _afterPhotos : const <XFile>[],
      );

      if (!mounted) return;
      _showMessage(successMessage);
      await widget.onUpdated();
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPending = widget.anomaly.status == 'En attente';
    final isInProgress = widget.anomaly.status == 'En cours';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7FB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE1E8EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Actions de traitement',
            style: TextStyle(
              color: navyColor,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          if (isPending) ...[
            const Text(
              'Démarrer le traitement de cette anomalie.',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentController,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Commentaire (facultatif)',
                prefixIcon: Icon(Icons.comment_outlined),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSaving
                    ? null
                    : () => _updateStatus(
                          newStatus: 'EN_COURS_DE_TRAITEMENT',
                          successMessage: 'Traitement démarré.',
                        ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.play_arrow),
                label: const Text('DÉMARRER LE TRAITEMENT'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF3975C6),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ] else if (isInProgress) ...[
            if (widget.role == 'ADMIN' || widget.role == 'CHEF_SECTEUR') ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isSaving ? null : _sendManualEmail,
                  icon: const Icon(Icons.email_outlined),
                  label: const Text('ENVOYER PAR E-MAIL'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: const BorderSide(color: primaryColor),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'Ajoutez les photos après intervention pour clôturer cette anomalie.',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentController,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Commentaire de traitement (facultatif)',
                prefixIcon: Icon(Icons.comment_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _takeAfterPhoto,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Prendre une photo'),
                ),
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _pickAfterPhotos,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Choisir dans la galerie'),
                ),
              ],
            ),
            if (_afterPhotos.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${_afterPhotos.length}/10 photo(s) sélectionnée(s)',
                  style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
                ),
              ),
            if (_afterPhotos.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _afterPhotos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, index) => ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.file(
                      File(_afterPhotos[index].path),
                      width: 82,
                      height: 82,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSaving
                    ? null
                    : () => _updateStatus(
                          newStatus: 'TRAITEE',
                          successMessage: 'Anomalie clôturée avec succès.',
                        ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: const Text('CLÔTURER L’ANOMALIE'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF25945C),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ] else
            const Text(
              'Cette anomalie est déjà traitée. Aucune action disponible.',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class RemotePhotoThumbnail extends StatelessWidget {
  final int photoId;
  final double size;

  const RemotePhotoThumbnail({super.key, required this.photoId, this.size = 105});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: ApiService.getAnomalyPhoto(photoId),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final imageBytes = snapshot.data!;
          return GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (dialogContext) => Dialog(
                backgroundColor: Colors.black,
                insetPadding: const EdgeInsets.all(12),
                child: Stack(
                  children: [
                    Center(
                      child: InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 5,
                        child: Image.memory(
                          imageBytes,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white,
                              size: 48,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                imageBytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _placeholder(),
              ),
            ),
          );
        }
        if (snapshot.hasError) return _placeholder();
        return SizedBox(
          width: size,
          height: size,
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      },
    );
  }

  Widget _placeholder() => Container(
        width: size,
        height: size,
        color: const Color(0xFFE5F3F4),
        child: const Icon(Icons.broken_image_outlined, color: primaryColor),
      );
}

// ================= PROFIL ET COMPOSANTS =================

class ProfilePage extends StatelessWidget {
  final String technician;
  final String role;
  final VoidCallback onLogout;

  const ProfilePage({
    super.key,
    required this.technician,
    required this.role,
    required this.onLogout,
  });

  Future<void> _openChangePassword(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => const ChangePasswordDialog(),
    );

    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mot de passe modifié avec succès.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleLabel = role == 'ADMIN'
        ? 'Administrateur'
        : role == 'CHEF_SERVICE'
            ? 'Chef de service'
            : role == 'CHEF_SECTEUR'
                ? 'Chef de secteur'
                : 'Technicien';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon profil'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            const SizedBox(height: 8),
            const CircleAvatar(
              radius: 42,
              backgroundColor: primaryColor,
              child: Icon(Icons.person, color: Colors.white, size: 42),
            ),
            const SizedBox(height: 15),
            Text(
              technician,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: navyColor,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Compte connecté',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.blueGrey),
            ),
            const SizedBox(height: 25),
            InfoLine(
              icon: Icons.badge_outlined,
              label: 'Rôle',
              value: roleLabel,
            ),
            const InfoLine(
              icon: Icons.security_outlined,
              label: 'Authentification',
              value: 'Session sécurisée active',
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton.icon(
                onPressed: () => _openChangePassword(context),
                icon: const Icon(Icons.lock_reset),
                label: const Text(
                  'CHANGER MON MOT DE PASSE',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryColor,
                  side: const BorderSide(color: primaryColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: onLogout,
                icon: const Icon(Icons.logout),
                label: const Text(
                  'SE DÉCONNECTER',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Vous serez redirigé vers la page de connexion.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key});

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await UserApiService.changePassword(
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      final message = error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  InputDecoration _passwordDecoration({
    required String label,
    required bool hidden,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        onPressed: onToggle,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.lock_reset, color: primaryColor),
          SizedBox(width: 10),
          Expanded(child: Text('Changer le mot de passe')),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Saisissez votre mot de passe actuel, puis choisissez un nouveau mot de passe.',
                style: TextStyle(color: Colors.blueGrey, fontSize: 13),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _currentPasswordController,
                obscureText: _hideCurrent,
                decoration: _passwordDecoration(
                  label: 'Mot de passe actuel',
                  hidden: _hideCurrent,
                  onToggle: () => setState(() => _hideCurrent = !_hideCurrent),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Saisissez votre mot de passe actuel.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _newPasswordController,
                obscureText: _hideNew,
                decoration: _passwordDecoration(
                  label: 'Nouveau mot de passe',
                  hidden: _hideNew,
                  onToggle: () => setState(() => _hideNew = !_hideNew),
                ),
                validator: (value) {
                  if (value == null || value.length < 12) {
                    return 'Minimum 12 caractères.';
                  }
                  if (value == _currentPasswordController.text) {
                    return 'Le nouveau mot de passe doit être différent.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _hideConfirm,
                decoration: _passwordDecoration(
                  label: 'Confirmer le nouveau mot de passe',
                  hidden: _hideConfirm,
                  onToggle: () => setState(() => _hideConfirm = !_hideConfirm),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Confirmez le nouveau mot de passe.';
                  }
                  if (value != _newPasswordController.text) {
                    return 'Les deux mots de passe ne correspondent pas.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(false),
          child: const Text('ANNULER'),
        ),
        FilledButton(
          onPressed: _isLoading ? null : _submit,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('ENREGISTRER'),
        ),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const SectionTitle({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: navyColor,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            color: Colors.blueGrey,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class InfoLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const InfoLine({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: primaryColor),
          const SizedBox(width: 10),
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.blueGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: navyColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 58, color: Colors.blueGrey.shade300),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                color: navyColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.blueGrey, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class PlaceholderPage extends StatelessWidget {
  final String title;
  final IconData icon;
  final String description;

  const PlaceholderPage({
    super.key,
    required this.title,
    required this.icon,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 75, color: primaryColor),
              const SizedBox(height: 20),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: navyColor,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.blueGrey, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
