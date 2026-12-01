
import 'package:material_ui/material_ui.dart';

import '../services/sales_service.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  bool _loading = true;
  String? _error;

  List<dynamic> _sales = [];

  DateTime? _dateDebut;
  DateTime? _dateFin;

  String _statut = '';

  int _totalVentes = 0;
  double _chiffreAffaires = 0;
  double _beneficeBrut = 0;

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _toInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _money(dynamic value) {
    return '${_toDouble(value).toStringAsFixed(2)} USD';
  }

  String _dateParameter(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  Future<void> _loadSales() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await SalesService.fetchSales(
      dateDebut: _dateDebut == null ? null : _dateParameter(_dateDebut!),
      dateFin: _dateFin == null ? null : _dateParameter(_dateFin!),
      statut: _statut.isEmpty ? null : _statut,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      setState(() {
        _sales = result['data'] as List? ?? [];
        _totalVentes = _toInt(result['total_ventes']);
        _chiffreAffaires = _toDouble(result['cumul_chiffre_affaires']);
        _beneficeBrut = _toDouble(result['cumul_benefice_brut']);
        _loading = false;
      });
    } else {
      setState(() {
        _error = result['message']?.toString() ??
            'Impossible de charger les ventes.';
        _loading = false;
      });
    }
  }

  Future<void> _selectDate({required bool debut}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: debut
          ? (_dateDebut ?? DateTime.now())
          : (_dateFin ?? _dateDebut ?? DateTime.now()),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: debut ? 'Date de début' : 'Date de fin',
    );

    if (selected == null || !mounted) return;

    setState(() {
      if (debut) {
        _dateDebut = selected;
        if (_dateFin != null && _dateFin!.isBefore(selected)) {
          _dateFin = selected;
        }
      } else {
        _dateFin = selected;
        if (_dateDebut != null && selected.isBefore(_dateDebut!)) {
          _dateDebut = selected;
        }
      }
    });

    _loadSales();
  }

  void _resetFilters() {
    setState(() {
      _dateDebut = null;
      _dateFin = null;
      _statut = '';
    });
    _loadSales();
  }

  String _displayDate(dynamic value) {
    if (value == null) return 'Date inconnue';

    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return value.toString();

    final local = parsed.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'VALIDEE':
      case 'VALIDÉE':
      case 'PAYEE':
      case 'PAYÉE':
        return Colors.green;
      case 'ANNULEE':
      case 'ANNULÉE':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  Future<void> _openSaleDetails(dynamic sale) async {
    final id = _toInt(sale['id']);

    if (id <= 0) {
      _showMessage('Identifiant de vente invalide.');
      return;
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final result = await SalesService.fetchSaleById(id);

    if (!mounted) return;

    Navigator.of(context, rootNavigator: true).pop();

    if (result['success'] != true) {
      _showMessage(result['message']?.toString() ?? 'Erreur de chargement.');
      return;
    }

    final details = result['data'] as Map<String, dynamic>? ?? {};

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final articles = details['articles'] is List
            ? details['articles'] as List
            : <dynamic>[];

        return AlertDialog(
          title: Text(
            'Facture ${details['numero_facture'] ?? '#$id'}',
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Date : ${_displayDate(details['date_vente'])}'),
                  const SizedBox(height: 8),
                  Text('Client : ${details['client_nom'] ?? 'Client'}'),
                  const Divider(height: 24),
                  const Text(
                    'Articles',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (articles.isEmpty)
                    const Text('Aucun article disponible.')
                  else
                    ...articles.map((article) {
                      final item = article is Map
                          ? Map<String, dynamic>.from(article)
                          : <String, dynamic>{};

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item['nom_produit']?.toString() ??
                                    item['nom']?.toString() ??
                                    'Produit',
                              ),
                            ),
                            Text(
                              '${item['quantite'] ?? 0} × '
                              '${_money(item['prix_unitaire'])}',
                            ),
                          ],
                        ),
                      );
                    }),
                  const Divider(height: 24),
                  Text(
                    'Total : ${_money(details['montant_total'])}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Paiement : ${details['mode_paiement'] ?? '-'}'),
                  Text('Statut : ${details['statut'] ?? '-'}'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _cancelSale(dynamic sale) async {
    final id = _toInt(sale['id']);
    final invoice = sale['numero_facture']?.toString() ?? '#$id';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Annuler cette vente ?'),
        content: Text(
          'Voulez-vous vraiment annuler la facture $invoice ?\n\n'
          'Le stock sera restauré automatiquement par le serveur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);

    final result = await SalesService.cancelSale(id);

    if (!mounted) return;

    if (result['success'] == true) {
      _showMessage(
        result['message']?.toString() ?? 'Vente annulée avec succès.',
      );
      await _loadSales();
    } else {
      setState(() => _loading = false);
      _showMessage(
        result['message']?.toString() ?? 'Impossible d’annuler la vente.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _statCard(String title, String value, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, size: 30, color: Colors.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 5),
                  Text(
                    value,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Filtres de recherche',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _selectDate(debut: true),
                  icon: const Icon(Icons.calendar_today),
                  label: Text(
                    _dateDebut == null
                        ? 'Date début'
                        : _dateParameter(_dateDebut!),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _selectDate(debut: false),
                  icon: const Icon(Icons.event),
                  label: Text(
                    _dateFin == null
                        ? 'Date fin'
                        : _dateParameter(_dateFin!),
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<String>(
                    initialValue: _statut,
                    decoration: const InputDecoration(
                      labelText: 'Statut',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: '', child: Text('Tous')),
                      DropdownMenuItem(
                        value: 'VALIDEE',
                        child: Text('Validées'),
                      ),
                      DropdownMenuItem(
                        value: 'ANNULEE',
                        child: Text('Annulées'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _statut = value ?? '');
                      _loadSales();
                    },
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Réinitialiser'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaleCard(dynamic sale) {
    final item = sale is Map
        ? Map<String, dynamic>.from(sale)
        : <String, dynamic>{};

    final status = item['statut']?.toString() ?? 'INCONNU';
    final isCancelled = status.toUpperCase().contains('ANNUL');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long, color: Colors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item['numero_facture']?.toString() ??
                        'Vente #${item['id'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Chip(
                  label: Text(status),
                  backgroundColor: _statusColor(status).withValues(alpha: 0.12),
                  labelStyle: TextStyle(
                    color: _statusColor(status),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Date : ${_displayDate(item['date_vente'])}'),
            Text('Client : ${item['client_nom'] ?? 'Client'}'),
            Text('Vendeur : ${item['administrateur_vendeur'] ?? '-'}'),
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _money(item['montant_total']),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  item['mode_paiement']?.toString() ?? '-',
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openSaleDetails(item),
                  icon: const Icon(Icons.visibility),
                  label: const Text('Détails'),
                ),
                if (!isCancelled)
                  TextButton.icon(
                    onPressed: () => _cancelSale(item),
                    icon: const Icon(Icons.cancel, color: Colors.red),
                    label: const Text(
                      'Annuler',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historique des ventes'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _loadSales,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSales,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 850 ? 3 : 1;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: columns == 1 ? 3.2 : 2.2,
                  children: [
                    _statCard(
                      'Nombre de ventes',
                      '$_totalVentes',
                      Icons.point_of_sale,
                    ),
                    _statCard(
                      'Chiffre d’affaires',
                      _money(_chiffreAffaires),
                      Icons.payments,
                    ),
                    _statCard(
                      'Bénéfice brut',
                      _money(_beneficeBrut),
                      Icons.trending_up,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            _buildFilters(),
            const SizedBox(height: 16),
            const Text(
              'Liste des ventes',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline,
                          color: Colors.red, size: 40),
                      const SizedBox(height: 10),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: _loadSales,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              )
            else if (_sales.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(25),
                  child: Center(
                    child: Text('Aucune vente trouvée pour ces critères.'),
                  ),
                ),
              )
            else
              ..._sales.map(_buildSaleCard),
          ],
        ),
      ),
    );
  }
}
