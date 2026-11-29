import 'package:flutter/material.dart';
import 'services/api_service.dart';

const Color _challengePrimary = Color(0xFF087E8B);
const Color _challengeNavy = Color(0xFF102A43);
const Color _challengeBackground = Color(0xFFF4F7FB);

class ChallengePage extends StatefulWidget {
  const ChallengePage({super.key});

  @override
  State<ChallengePage> createState() => _ChallengePageState();
}

class _ChallengePageState extends State<ChallengePage> {
  List<Map<String, dynamic>> ranking = [];
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadRanking();
  }

  Future<void> loadRanking() async {
    if (!mounted) return;
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    try {
      final result = await ApiService.getTechnicianChallenge();
      if (!mounted) return;
      setState(() {
        ranking = result;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        errorMessage = error.toString().replaceFirst('Exception: ', '');
        isLoading = false;
      });
    }
  }

  int _count(Map<String, dynamic> item) =>
      int.tryParse((item['anomalies_count'] ?? 0).toString()) ?? 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _challengeBackground,
      appBar: AppBar(
        title: const Text('Challenge technicien',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Actualiser le classement',
            onPressed: isLoading ? null : loadRanking,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: loadRanking,
        child: isLoading
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 220),
                  Center(child: CircularProgressIndicator()),
                ],
              )
            : errorMessage != null
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 120),
                      const Icon(Icons.cloud_off_outlined,
                          size: 54, color: Colors.redAccent),
                      const SizedBox(height: 16),
                      Text(errorMessage!, textAlign: TextAlign.center,
                          style: const TextStyle(color: _challengeNavy)),
                      const SizedBox(height: 16),
                      Center(
                        child: FilledButton.icon(
                          onPressed: loadRanking,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Réessayer'),
                        ),
                      ),
                    ],
                  )
                : ranking.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 150),
                          Icon(Icons.emoji_events_outlined,
                              size: 58, color: _challengePrimary),
                          SizedBox(height: 16),
                          Center(
                            child: Text('Aucun technicien dans le classement.',
                                style: TextStyle(color: _challengeNavy)),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: _challengeNavy,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.emoji_events,
                                    color: Colors.amber, size: 38),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Classement général',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 4),
                                      Text('${ranking.length} technicien(s) classé(s)',
                                          style: const TextStyle(color: Colors.white70)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                            child: Text(
                              'Classement selon le nombre total d’anomalies déclarées',
                              style: TextStyle(
                                  color: _challengeNavy,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                          ...ranking.map((item) {
                            final rank =
                                int.tryParse((item['rank'] ?? '').toString()) ?? 0;
                            final name =
                                (item['technician_name'] ?? 'Technicien').toString();
                            final count = _count(item);
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 15, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(color: const Color(0xFFE3EAF0)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: rank == 1
                                          ? const Color(0xFFFFF1C2)
                                          : const Color(0xFFEAF3F5),
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Text('#$rank',
                                        style: const TextStyle(
                                            color: _challengeNavy,
                                            fontWeight: FontWeight.bold)),
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Text(name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: _challengeNavy,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 15)),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text('$count',
                                          style: const TextStyle(
                                              color: _challengePrimary,
                                              fontSize: 22,
                                              fontWeight: FontWeight.bold)),
                                      const Text('anomalies',
                                          style: TextStyle(
                                              color: Colors.black54, fontSize: 11)),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
      ),
    );
  }
}
