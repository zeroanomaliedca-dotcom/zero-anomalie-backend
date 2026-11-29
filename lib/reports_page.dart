
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:public_file_saver/public_file_saver.dart';

import 'services/api_service.dart';

const Color _primaryColor = Color(0xFF087E8B);
const Color _navyColor = Color(0xFF102A43);

const String _powerPointMimeType =
    'application/vnd.openxmlformats-officedocument.presentationml.presentation';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  DateTime startDate = DateTime(DateTime.now().year, 1, 1);
  DateTime endDate = DateTime.now();

  List<Map<String, dynamic>> sectors = [];
  List<Map<String, dynamic>> categories = [];

  Set<int> selectedSectorIds = {};
  Set<int> selectedCategoryIds = {};

  bool isLoadingOptions = true;
  bool isGenerating = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadOptions();
  }

  Future<void> loadOptions() async {
    setState(() {
      isLoadingOptions = true;
      errorMessage = null;
    });

    try {
      final result = await ApiService.getReportOptions();

      final loadedSectors =
          (result['sectors'] as List? ?? [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();

      final loadedCategories =
          (result['categories'] as List? ?? [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();

      if (!mounted) return;

      setState(() {
        sectors = loadedSectors;
        categories = loadedCategories;

        selectedSectorIds = loadedSectors
            .map((item) => int.tryParse('${item['id']}'))
            .whereType<int>()
            .toSet();

        selectedCategoryIds = loadedCategories
            .map((item) => int.tryParse('${item['id']}'))
            .whereType<int>()
            .toSet();

        isLoadingOptions = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoadingOptions = false;
        errorMessage =
            error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String formatDate(DateTime date) {
    return DateFormat('dd/MM/yyyy').format(date);
  }

  Future<void> chooseDate({required bool isStart}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: isStart ? startDate : endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: isStart ? 'Date de début' : 'Date de fin',
      cancelText: 'Annuler',
      confirmText: 'Valider',
    );

    if (selected == null || !mounted) return;

    setState(() {
      if (isStart) {
        startDate = selected;
        if (endDate.isBefore(startDate)) {
          endDate = startDate;
        }
      } else {
        endDate = selected;
        if (startDate.isAfter(endDate)) {
          startDate = endDate;
        }
      }
    });
  }

  void toggleSector(int id, bool checked) {
    setState(() {
      if (checked) {
        selectedSectorIds.add(id);
      } else {
        selectedSectorIds.remove(id);
      }
    });
  }

  void toggleCategory(int id, bool checked) {
    setState(() {
      if (checked) {
        selectedCategoryIds.add(id);
      } else {
        selectedCategoryIds.remove(id);
      }
    });
  }

  void selectAllSectors(bool checked) {
    setState(() {
      selectedSectorIds = checked
          ? sectors
              .map((item) => int.tryParse('${item['id']}'))
              .whereType<int>()
              .toSet()
          : {};
    });
  }

  void selectAllCategories(bool checked) {
    setState(() {
      selectedCategoryIds = checked
          ? categories
              .map((item) => int.tryParse('${item['id']}'))
              .whereType<int>()
              .toSet()
          : {};
    });
  }

  Future<void> generateReport() async {
    if (isGenerating) return;

    if (selectedSectorIds.isEmpty) {
      showMessage('Sélectionnez au moins un secteur.');
      return;
    }

    if (selectedCategoryIds.isEmpty) {
      showMessage('Sélectionnez au moins une catégorie.');
      return;
    }

    if (startDate.isAfter(endDate)) {
      showMessage('La date de début doit précéder la date de fin.');
      return;
    }

    setState(() => isGenerating = true);

    try {
      final result = await ApiService.generatePowerPointReport(
        startDate: DateFormat('yyyy-MM-dd').format(startDate),
        endDate: DateFormat('yyyy-MM-dd').format(endDate),
        sectorIds: selectedSectorIds.toList(),
        categoryIds: selectedCategoryIds.toList(),
      );

      if (!mounted) return;

      final dynamic rawBytes = result['bytes'];
      final String filename =
          (result['filename'] ?? 'rapport_zero_anomalie.pptx').toString();

      if (rawBytes == null) {
        throw Exception('Le fichier PowerPoint reçu est vide.');
      }

      final savedFile = await PublicFileSaver().save(
        bytes: rawBytes,
        fileName: filename,
        mimeType: _powerPointMimeType,
      );

      if (!mounted) return;

      if (savedFile == null || !savedFile.isSuccess) {
        showMessage(
          'L’enregistrement du rapport a échoué.',
          isError: true,
        );
        return;
      }

      showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.check_circle,
            color: Colors.green,
            size: 48,
          ),
          title: const Text('Téléchargement réussi'),
          content: Text(
            'Le rapport PowerPoint a été enregistré avec succès.\n\n'
            'Fichier : ${savedFile.fileName}\n\n'
            'Emplacement : Téléchargements',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      showMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => isGenerating = false);
      }
    }
  }

  void showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red.shade700 : _primaryColor,
      ),
    );
  }

  Widget buildDateCard({
    required String title,
    required DateTime date,
    required VoidCallback onTap,
    required IconData icon,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE1E8EF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: _primaryColor, size: 19),
                  const SizedBox(width: 7),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.blueGrey,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                formatDate(date),
                style: const TextStyle(
                  color: _navyColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildSectionCard({
    required String title,
    required String subtitle,
    required List<Map<String, dynamic>> items,
    required Set<int> selectedIds,
    required ValueChanged<bool> onSelectAll,
    required Function(int, bool) onToggle,
    required IconData icon,
  }) {
    final allSelected =
        items.isNotEmpty && selectedIds.length == items.length;

    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE1E8EF)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: _primaryColor),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: _navyColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Text(
                  '${selectedIds.length}/${items.length}',
                  style: const TextStyle(
                    color: _primaryColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                color: Colors.blueGrey,
                fontSize: 12,
              ),
            ),
            const Divider(height: 22),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Tout sélectionner',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              value: allSelected,
              onChanged: (value) =>
                  onSelectAll(value ?? false),
            ),
            const Divider(height: 12),
            ...items.map((item) {
              final id = int.tryParse('${item['id']}');
              if (id == null) return const SizedBox.shrink();

              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  (item['name'] ?? 'Sans nom').toString(),
                ),
                value: selectedIds.contains(id),
                onChanged: (value) =>
                    onToggle(id, value ?? false),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rapports PowerPoint'),
        actions: [
          IconButton(
            tooltip: 'Actualiser les listes',
            onPressed: isLoadingOptions ? null : loadOptions,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: isLoadingOptions
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(25),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 45,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 15),
                        FilledButton.icon(
                          onPressed: loadOptions,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: _navyColor,
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.description_outlined,
                              color: Colors.white,
                              size: 37,
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Génération du rapport',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 17,
                                    ),
                                  ),
                                  SizedBox(height: 5),
                                  Text(
                                    'Le rapport PowerPoint sera enregistré dans le dossier Téléchargements de votre téléphone.',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'Période du rapport',
                        style: TextStyle(
                          color: _navyColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 11),
                      Row(
                        children: [
                          buildDateCard(
                            title: 'Date de début',
                            date: startDate,
                            icon: Icons.calendar_today,
                            onTap: () =>
                                chooseDate(isStart: true),
                          ),
                          const SizedBox(width: 10),
                          buildDateCard(
                            title: 'Date de fin',
                            date: endDate,
                            icon: Icons.event,
                            onTap: () =>
                                chooseDate(isStart: false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      buildSectionCard(
                        title: 'Secteurs',
                        subtitle:
                            'Sélectionnez un ou plusieurs secteurs.',
                        items: sectors,
                        selectedIds: selectedSectorIds,
                        icon: Icons.location_city_outlined,
                        onSelectAll: selectAllSectors,
                        onToggle: toggleSector,
                      ),
                      const SizedBox(height: 14),
                      buildSectionCard(
                        title: 'Catégories',
                        subtitle:
                            'Sélectionnez une ou plusieurs catégories.',
                        items: categories,
                        selectedIds: selectedCategoryIds,
                        icon: Icons.category_outlined,
                        onSelectAll: selectAllCategories,
                        onToggle: toggleCategory,
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 55,
                        child: FilledButton.icon(
                          onPressed: isGenerating
                              ? null
                              : generateReport,
                          style: FilledButton.styleFrom(
                            backgroundColor: _primaryColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(13),
                            ),
                          ),
                          icon: isGenerating
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.download_outlined,
                                ),
                          label: Text(
                            isGenerating
                                ? 'Génération du rapport en cours...'
                                : 'TÉLÉCHARGER LE RAPPORT',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 50,
                        child: OutlinedButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.email_outlined),
                          label: const Text('ENVOYER PAR E-MAIL'),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
    );
  }
}
