
import 'package:flutter/material.dart';

import 'services/api_service.dart';
import 'services/user_api_service.dart';

const Color _usersPrimary = Color(0xFF087E8B);
const Color _usersNavy = Color(0xFF102A43);

class UsersPage extends StatefulWidget {
  final bool canCreateUsers;

  const UsersPage({
    super.key,
    this.canCreateUsers = true,
  });

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  List<Map<String, dynamic>> users = [];
  List<Map<String, dynamic>> sectors = [];
  bool loading = true;
  String? error;
  String search = '';
  String roleFilter = 'TOUS';

  @override
  void initState() {
    super.initState();
    loadData();
  }

  Future<void> loadData() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final results = await Future.wait([
        UserApiService.getUsers(),
        ApiService.getSectors(),
      ]);

      if (!mounted) return;

      setState(() {
        users = results[0] as List<Map<String, dynamic>>;
        sectors = results[1] as List<Map<String, dynamic>>;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get filteredUsers {
    final query = search.trim().toLowerCase();

    return users.where((user) {
      final matchesRole =
          roleFilter == 'TOUS' || user['role']?.toString() == roleFilter;

      final text = [
        user['username'],
        user['full_name'],
        user['role'],
        if (user['sectors'] is List) ...(user['sectors'] as List),
      ].join(' ').toLowerCase();

      return matchesRole && (query.isEmpty || text.contains(query));
    }).toList()
      ..sort((a, b) => (a['full_name'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['full_name'] ?? '').toString().toLowerCase()));
  }

  Future<void> openUserForm({Map<String, dynamic>? user}) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UserFormDialog(
        user: user,
        sectors: sectors,
      ),
    );

    if (result == true) await loadData();
  }

  // =====================================================
  // ACTIVER / DESACTIVER UN UTILISATEUR
  // =====================================================

  Future<void> changeStatus(Map<String, dynamic> user) async {
    final id = int.tryParse('${user['id']}');

    if (id == null) return;

    final active = user['is_active'] == true;
    final next = !active;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(next ? 'Activer le compte' : 'Désactiver le compte'),
        content: Text(
          'Voulez-vous ${next ? 'activer' : 'désactiver'} le compte de '
          '${user['full_name'] ?? user['username']} ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(next ? 'Activer' : 'Désactiver'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await UserApiService.setUserStatus(
        userId: id,
        isActive: next,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(next ? 'Compte activé.' : 'Compte désactivé.'),
        ),
      );

      await loadData();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  // =====================================================
  // SUPPRESSION LOGIQUE D'UN UTILISATEUR
  // =====================================================

  Future<void> deleteUser(Map<String, dynamic> user) async {
    final id = int.tryParse('${user['id']}');

    if (id == null) return;

    final fullName =
        (user['full_name'] ?? user['username'] ?? 'cet utilisateur').toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.warning_amber_rounded,
          size: 42,
          color: Colors.red.shade700,
        ),
        title: const Text('Supprimer le compte ?'),
        content: Text(
          'Voulez-vous vraiment supprimer le compte de $fullName ?\n\n'
          'Le compte ne sera plus accessible ni visible dans la liste.\n\n'
          'Important : les anciennes anomalies, photos et interventions '
          'resteront conservées dans l\'historique.',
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

    if (confirmed != true || !mounted) return;

    try {
      await UserApiService.deleteUser(userId: id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Compte supprimé. Son historique est conservé.',
          ),
          backgroundColor: Color(0xFF087E8B),
        ),
      );

      await loadData();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount =
        users.where((u) => u['is_active'] == true).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des utilisateurs'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: widget.canCreateUsers
          ? FloatingActionButton.extended(
              onPressed: () => openUserForm(),
              backgroundColor: _usersPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Créer un compte'),
            )
          : null,
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? _errorView()
                : RefreshIndicator(
                    onRefresh: loadData,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _countCard(
                                'Comptes',
                                users.length.toString(),
                                Icons.people_alt_outlined,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _countCard(
                                'Actifs',
                                activeCount.toString(),
                                Icons.verified_user_outlined,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText:
                                'Rechercher un nom, identifiant, secteur...',
                          ),
                          onChanged: (value) {
                            setState(() => search = value);
                          },
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          value: roleFilter,
                          decoration: const InputDecoration(
                            labelText: 'Filtrer par rôle',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'TOUS',
                              child: Text('Tous les rôles'),
                            ),
                            DropdownMenuItem(
                              value: 'CHEF_SERVICE',
                              child: Text('Chef de service'),
                            ),
                            DropdownMenuItem(
                              value: 'CHEF_SECTEUR',
                              child: Text('Chef de secteur'),
                            ),
                            DropdownMenuItem(
                              value: 'TECHNICIEN',
                              child: Text('Technicien'),
                            ),
                            DropdownMenuItem(
                              value: 'ADMIN',
                              child: Text('Administrateur'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              roleFilter = value ?? 'TOUS';
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '${filteredUsers.length} utilisateur(s)',
                          style: const TextStyle(
                            color: _usersNavy,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (filteredUsers.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 40),
                            child: Center(
                              child: Text(
                                'Aucun utilisateur correspondant.',
                              ),
                            ),
                          ),
                        ...filteredUsers.map(_userCard),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: loadData,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );

  Widget _countCard(String label, String value, IconData icon) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFFE1E8EF)),
        ),
        child: Row(
          children: [
            Icon(icon, color: _usersPrimary, size: 27),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: _usersNavy,
                    ),
                  ),
                  Text(
                    label,
                    style: const TextStyle(color: Colors.blueGrey),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  // =====================================================
  // CARTE UTILISATEUR
  // =====================================================

  Widget _userCard(Map<String, dynamic> user) {
    final role = (user['role'] ?? '').toString();
    final isActive = user['is_active'] == true;
    final isAdmin = role == 'ADMIN';

    final sectorNames = user['sectors'] is List
        ? (user['sectors'] as List).join(', ')
        : '—';

    final subtitle = role == 'CHEF_SERVICE'
        ? 'Chef de service'
        : role == 'CHEF_SECTEUR'
            ? 'Chef de secteur'
            : role == 'TECHNICIEN'
                ? 'Technicien'
                : 'Administrateur';

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: Color(0xFFE1E8EF)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFFD9F0F1),
                  foregroundColor: _usersPrimary,
                  child: Icon(
                    isAdmin
                        ? Icons.admin_panel_settings
                        : Icons.person,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (user['full_name'] ??
                                user['username'] ??
                                '')
                            .toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _usersNavy,
                        ),
                      ),
                      Text(
                        '@${user['username'] ?? ''}',
                        style: const TextStyle(color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? const Color(0xFFE4F6EC)
                        : const Color(0xFFFFE8E8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isActive ? 'Actif' : 'Désactivé',
                    style: TextStyle(
                      color: isActive
                          ? Colors.green.shade800
                          : Colors.red.shade800,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            Row(
              children: [
                const Icon(
                  Icons.badge_outlined,
                  size: 18,
                  color: _usersPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(subtitle)),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: _usersPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    role == 'TECHNICIEN'
                        ? 'Affectation selon les interventions'
                        : (sectorNames.isEmpty
                            ? 'Aucun secteur'
                            : sectorNames),
                  ),
                ),
              ],
            ),
            if (!isAdmin) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => openUserForm(user: user),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 18,
                    ),
                    label: const Text('Modifier'),
                  ),
                  TextButton.icon(
                    onPressed: () => changeStatus(user),
                    icon: Icon(
                      isActive
                          ? Icons.block
                          : Icons.check_circle_outline,
                      size: 18,
                    ),
                    label: Text(
                      isActive ? 'Désactiver' : 'Activer',
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: isActive
                          ? Colors.red.shade700
                          : Colors.green.shade700,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => deleteUser(user),
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 18,
                    ),
                    label: const Text('Supprimer'),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}


// =====================================================
// FORMULAIRE CREATION / MODIFICATION
// =====================================================

class _UserFormDialog extends StatefulWidget {
  final Map<String, dynamic>? user;
  final List<Map<String, dynamic>> sectors;

  const _UserFormDialog({
    required this.user,
    required this.sectors,
  });

  @override
  State<_UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<_UserFormDialog> {
  final formKey = GlobalKey<FormState>();

  late final TextEditingController usernameController;
  late final TextEditingController fullNameController;

  final passwordController = TextEditingController();

  late String role;
  late Set<int> selectedSectorIds;

  bool saving = false;

  bool get editing => widget.user != null;

  @override
  void initState() {
    super.initState();

    usernameController = TextEditingController(
      text: (widget.user?['username'] ?? '').toString(),
    );

    fullNameController = TextEditingController(
      text: (widget.user?['full_name'] ?? '').toString(),
    );

    role = (widget.user?['role'] ?? 'TECHNICIEN').toString();

    selectedSectorIds = ((widget.user?['sector_ids'] as List?) ?? [])
        .map((value) => int.tryParse(value.toString()))
        .whereType<int>()
        .toSet();
  }

  @override
  void dispose() {
    usernameController.dispose();
    fullNameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // =====================================================
  // SELECTION DES SECTEURS
  // =====================================================

  Future<void> chooseSectors() async {
    final temp = Set<int>.from(selectedSectorIds);

    final result = await showDialog<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Sélectionner les secteurs'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: widget.sectors.map((sector) {
                  final id = int.tryParse('${sector['id']}');

                  if (id == null) {
                    return const SizedBox.shrink();
                  }

                  return CheckboxListTile(
                    value: temp.contains(id),
                    title: Text(
                      (sector['name'] ?? 'Secteur $id').toString(),
                    ),
                    onChanged: (checked) {
                      setDialogState(() {
                        if (checked == true) {
                          temp.add(id);
                        } else {
                          temp.remove(id);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, temp),
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );

    if (result != null) {
      setState(() => selectedSectorIds = result);
    }
  }

  // =====================================================
  // ENREGISTRER UN UTILISATEUR
  // =====================================================

  Future<void> save() async {
    if (saving || !formKey.currentState!.validate()) return;

    if (role == 'CHEF_SECTEUR' && selectedSectorIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Un chef de secteur doit avoir au moins un secteur.',
          ),
        ),
      );
      return;
    }

    if (role == 'TECHNICIEN' || role == 'CHEF_SERVICE') {
      selectedSectorIds.clear();
    }

    setState(() => saving = true);

    try {
      if (editing) {
        await UserApiService.updateUser(
          userId: int.parse(widget.user!['id'].toString()),
          fullName: fullNameController.text.trim(),
          role: role,
          sectorIds: selectedSectorIds.toList(),
          password: passwordController.text.isEmpty
              ? null
              : passwordController.text,
        );
      } else {
        await UserApiService.createUser(
          username: usernameController.text.trim(),
          fullName: fullNameController.text.trim(),
          password: passwordController.text,
          role: role,
          sectorIds: selectedSectorIds.toList(),
        );
      }

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTechnician = role == 'TECHNICIEN' || role == 'CHEF_SERVICE';

    return AlertDialog(
      title: Text(
        editing ? 'Modifier le compte' : 'Créer un compte',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!editing) ...[
                  TextFormField(
                    controller: usernameController,
                    decoration: const InputDecoration(
                      labelText: 'Identifiant de connexion',
                      prefixIcon: Icon(
                        Icons.account_circle_outlined,
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Identifiant obligatoire'
                            : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: fullNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nom complet',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty)
                          ? 'Nom complet obligatoire'
                          : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(
                    labelText: 'Rôle',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'TECHNICIEN',
                      child: Text('Technicien'),
                    ),
                    DropdownMenuItem(
                      value: 'CHEF_SERVICE',
                      child: Text('Chef de service'),
                    ),
                    DropdownMenuItem(
                      value: 'CHEF_SECTEUR',
                      child: Text('Chef de secteur'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        role = value;

                        if (role == 'TECHNICIEN' || role == 'CHEF_SERVICE') {
                          selectedSectorIds.clear();
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (!isTechnician) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: chooseSectors,
                      icon: const Icon(
                        Icons.location_on_outlined,
                      ),
                      label: Text(
                        selectedSectorIds.isEmpty
                            ? 'Choisir les secteurs'
                            : '${selectedSectorIds.length} secteur(s) sélectionné(s)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      role == 'CHEF_SERVICE'
                          ? 'Le chef de service a accès à tous les secteurs.'
                          : 'Le technicien n’a pas d’affectation fixe : '
                              'ses interventions déterminent le secteur.',
                      style: const TextStyle(
                        color: Colors.blueGrey,
                        fontSize: 12,
                      ),
                    ),
                  ),
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: editing
                        ? 'Nouveau mot de passe (facultatif)'
                        : 'Mot de passe',
                    prefixIcon: const Icon(Icons.lock_outline),
                  ),
                  validator: (value) {
                    if (!editing &&
                        (value == null || value.isEmpty)) {
                      return 'Mot de passe obligatoire';
                    }

                    if (value != null &&
                        value.isNotEmpty &&
                        value.length < 12) {
                      return '12 caractères minimum';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Le mot de passe est enregistré de manière sécurisée par le serveur.',
                  style: TextStyle(
                    color: Colors.blueGrey,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving
              ? null
              : () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          onPressed: saving ? null : save,
          icon: saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.save_outlined),
          label: Text(
            saving ? 'Enregistrement...' : 'Enregistrer',
          ),
        ),
      ],
    );
  }
}
