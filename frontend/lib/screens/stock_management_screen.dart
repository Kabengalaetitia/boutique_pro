import 'package:material_ui/material_ui.dart';

import '../services/product_service.dart';
import '../services/stock_service.dart';

class StockManagementScreen extends StatefulWidget {
  const StockManagementScreen({super.key});

  @override
  State<StockManagementScreen> createState() => _StockManagementScreenState();
}

class _StockManagementScreenState extends State<StockManagementScreen>
    with SingleTickerProviderStateMixin {
  static const Color primaryColor = Color(0xFF1E3A8A);
  static const Color backgroundColor = Color(0xFFF1F5F9);

  late TabController _tabController;

  bool _loading = true;
  bool _saving = false;

  List<dynamic> _products = [];
  List<dynamic> _movements = [];
  List<dynamic> _alerts = [];

  String _movementFilter = 'TOUS';
  int? _productFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatDate(dynamic value) {
    if (value == null) return 'Date inconnue';

    final date = DateTime.tryParse(value.toString());
    if (date == null) return value.toString();

    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month/$year à $hour:$minute';
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() => _loading = true);
    }

    final results = await Future.wait([
      ProductService.fetchProducts(),
      StockService.fetchMovements(
        productId: _productFilter,
        type: _movementFilter == 'TOUS' ? null : _movementFilter,
        limit: 200,
      ),
      StockService.fetchStockAlerts(),
    ]);

    if (!mounted) return;

    setState(() {
      _products = results[0] as List<dynamic>;

      final movementResult = results[1] as Map<String, dynamic>;
      _movements = movementResult['success'] == true
          ? List<dynamic>.from(movementResult['data'] ?? [])
          : [];

      final alertResult = results[2] as Map<String, dynamic>;
      _alerts = alertResult['success'] == true
          ? List<dynamic>.from(alertResult['data'] ?? [])
          : [];

      _loading = false;
    });

    final movementResult = results[1] as Map<String, dynamic>;
    final alertResult = results[2] as Map<String, dynamic>;

    if (movementResult['success'] != true) {
      _showMessage(
        movementResult['message'] ?? 'Impossible de charger les mouvements.',
        isError: true,
      );
    } else if (alertResult['success'] != true) {
      _showMessage(
        alertResult['message'] ?? 'Impossible de charger les alertes.',
        isError: true,
      );
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _refreshAfterOperation(String message) async {
    _showMessage(message);
    await _loadData();
  }

  Future<void> _openStockDialog({required bool isEntry}) async {
    if (_products.isEmpty) {
      _showMessage(
        'Aucun produit disponible. Ajoutez d’abord un produit au catalogue.',
        isError: true,
      );
      return;
    }

    final quantityController = TextEditingController();
    final motifController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    int? selectedProductId = _toInt(_products.first['id']);

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: !_saving,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final selectedProduct = _products.firstWhere(
              (product) => _toInt(product['id']) == selectedProductId,
              orElse: () => _products.first,
            );

            final currentStock = _toInt(selectedProduct['stock_actuel']);

            return AlertDialog(
              title: Row(
                children: [
                  Icon(
                    isEntry ? Icons.add_box : Icons.remove_circle,
                    color: isEntry ? Colors.green : Colors.orange.shade800,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isEntry ? 'Entrée de stock' : 'Sortie de stock',
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 420,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Produit',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          initialValue: selectedProductId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.inventory_2_outlined),
                          ),
                          items: _products.map((product) {
                            final id = _toInt(product['id']);
                            final name =
                                product['nom']?.toString() ??
                                'Produit sans nom';
                            final reference =
                                product['code_reference']?.toString() ?? '';

                            return DropdownMenuItem<int>(
                              value: id,
                              child: Text(
                                reference.isEmpty ? name : '$name ($reference)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            setDialogState(() {
                              selectedProductId = value;
                            });
                          },
                          validator: (value) {
                            if (value == null || value <= 0) {
                              return 'Sélectionnez un produit.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: backgroundColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Stock actuel : $currentStock unité(s)',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Quantité',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: quantityController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'Ex. : 10',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.numbers),
                          ),
                          validator: (value) {
                            final quantity = int.tryParse(value ?? '');
                            if (quantity == null || quantity <= 0) {
                              return 'Saisissez une quantité entière positive.';
                            }
                            if (!isEntry && quantity > currentStock) {
                              return 'Stock insuffisant. Disponible : $currentStock.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Motif',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: motifController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: isEntry
                                ? 'Ex. : Réapprovisionnement'
                                : 'Ex. : Produit endommagé, usage interne...',
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (!isEntry &&
                                (value == null || value.trim().isEmpty)) {
                              return 'Le motif de sortie est obligatoire.';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Annuler'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isEntry
                        ? Colors.green.shade700
                        : primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          final quantity = int.parse(
                            quantityController.text.trim(),
                          );

                          setDialogState(() {});
                          setState(() => _saving = true);

                          Map<String, dynamic> response;

                          if (isEntry) {
                            response = await StockService.createStockEntry(
                              productId: selectedProductId!,
                              quantity: quantity,
                              motif: motifController.text.trim().isEmpty
                                  ? null
                                  : motifController.text.trim(),
                            );
                          } else {
                            response = await StockService.createStockExit(
                              productId: selectedProductId!,
                              quantity: quantity,
                              motif: motifController.text.trim(),
                            );
                          }

                          if (!mounted) return;

                          setState(() => _saving = false);

                          if (response['success'] == true) {
                            if (!dialogContext.mounted) return;
                            Navigator.pop(dialogContext, response);
                          } else {
                            _showMessage(
                              response['message'] ?? 'Opération impossible.',
                              isError: true,
                            );
                          }
                        },
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(isEntry ? Icons.add : Icons.remove),
                  label: Text(
                    isEntry ? 'Enregistrer l’entrée' : 'Enregistrer la sortie',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    quantityController.dispose();
    motifController.dispose();

    if (result != null && mounted) {
      final responseData = result['data'];

      String message = result['message'] ?? 'Mouvement enregistré.';

      if (responseData is Map) {
        final newStock = responseData['nouveau_stock'];
        if (newStock != null) {
          message = '$message Nouveau stock : $newStock.';
        }
      }

      await _refreshAfterOperation(message);
    }
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: primaryColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.warehouse_outlined, color: Colors.white, size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Gestion du stock',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Suivez les entrées, les sorties et les alertes de vos produits.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: _saving
                    ? null
                    : () => _openStockDialog(isEntry: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.green.shade800,
                ),
                icon: const Icon(Icons.add),
                label: const Text('Entrée'),
              ),
              OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () => _openStockDialog(isEntry: false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                ),
                icon: const Icon(Icons.remove),
                label: const Text('Sortie'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards() {
    final totalProducts = _products.length;
    final totalAlerts = _alerts.length;
    final totalMovements = _movements.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 500;
        final cardWidth = compact
            ? (constraints.maxWidth - 10) / 2
            : (constraints.maxWidth - 20) / 3;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _summaryCard(
              width: cardWidth,
              title: 'Produits',
              value: '$totalProducts',
              icon: Icons.inventory_2_outlined,
              color: Colors.blue,
            ),
            _summaryCard(
              width: cardWidth,
              title: 'Mouvements',
              value: '$totalMovements',
              icon: Icons.swap_vert_circle_outlined,
              color: Colors.green,
            ),
            _summaryCard(
              width: cardWidth,
              title: 'Alertes',
              value: '$totalAlerts',
              icon: Icons.warning_amber_rounded,
              color: Colors.orange,
            ),
          ],
        );
      },
    );
  }

  Widget _summaryCard({
    required double width,
    required String title,
    required String value,
    required IconData icon,
    required MaterialColor color,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color.shade700, size: 25),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            title,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildMovementFilters() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        SizedBox(
          width: 150,
          child: DropdownButtonFormField<String>(
            initialValue: _movementFilter,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Type',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: const [
              DropdownMenuItem(value: 'TOUS', child: Text('Tous')),
              DropdownMenuItem(value: 'ENTREE', child: Text('Entrées')),
              DropdownMenuItem(value: 'SORTIE', child: Text('Sorties')),
            ],
            onChanged: (value) {
              setState(() => _movementFilter = value ?? 'TOUS');
              _loadData();
            },
          ),
        ),
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<int?>(
            initialValue: _productFilter,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Produit',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Tous les produits'),
              ),
              ..._products.map((product) {
                return DropdownMenuItem<int?>(
                  value: _toInt(product['id']),
                  child: Text(
                    product['nom']?.toString() ?? 'Produit',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }),
            ],
            onChanged: (value) {
              setState(() => _productFilter = value);
              _loadData();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMovementList() {
    if (_movements.isEmpty) {
      return _emptyState(
        Icons.swap_horiz,
        'Aucun mouvement trouvé',
        'Les entrées et sorties de stock apparaîtront ici.',
      );
    }

    return ListView.separated(
      itemCount: _movements.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      separatorBuilder: (_, _) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final movement = _movements[index] as Map<String, dynamic>;
        final type = movement['type_mouvement']?.toString() ?? '';
        final isEntry = type == 'ENTREE';
        final quantity = _toInt(movement['quantite']);

        final productName =
            movement['produit_nom']?.toString() ?? 'Produit inconnu';
        final reference = movement['produit_code_reference']?.toString() ?? '';
        final motif = movement['motif']?.toString() ?? 'Non précisé';

        return Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: isEntry
                    ? Colors.green.shade50
                    : Colors.orange.shade50,
                child: Icon(
                  isEntry ? Icons.south_west : Icons.north_east,
                  color: isEntry
                      ? Colors.green.shade700
                      : Colors.orange.shade800,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (reference.isNotEmpty)
                      Text(
                        'Réf. : $reference',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    const SizedBox(height: 5),
                    Text(
                      motif,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _formatDate(movement['date_mouvement']),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                    if (movement['administrateur_responsable'] != null)
                      Text(
                        'Responsable : ${movement['administrateur_responsable']}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isEntry ? '+' : '-'}$quantity',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                      color: isEntry
                          ? Colors.green.shade700
                          : Colors.orange.shade800,
                    ),
                  ),
                  Text(
                    isEntry ? 'ENTRÉE' : 'SORTIE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isEntry
                          ? Colors.green.shade700
                          : Colors.orange.shade800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${_toInt(movement['stock_apres'])} en stock',
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAlertsList() {
    if (_alerts.isEmpty) {
      return _emptyState(
        Icons.check_circle_outline,
        'Aucune alerte de stock',
        'Tous les produits sont au-dessus de leur seuil d’alerte.',
      );
    }

    return ListView.separated(
      itemCount: _alerts.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      separatorBuilder: (_, _) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final alert = _alerts[index] as Map<String, dynamic>;

        final stock = _toInt(alert['stock_actuel']);
        final threshold = _toInt(alert['seuil_alerte']);
        final quantityToOrder = _toInt(alert['quantite_a_commander']);
        final isOutOfStock = stock <= 0;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isOutOfStock
                  ? Colors.red.shade200
                  : Colors.orange.shade200,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isOutOfStock
                    ? Icons.error_outline
                    : Icons.warning_amber_rounded,
                color: isOutOfStock ? Colors.red : Colors.orange.shade800,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert['nom']?.toString() ?? 'Produit inconnu',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Stock : $stock | Seuil : $threshold',
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 12,
                      ),
                    ),
                    if (alert['categorie_nom'] != null)
                      Text(
                        'Catégorie : ${alert['categorie_nom']}',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 11,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'À commander : $quantityToOrder unité(s)',
                      style: TextStyle(
                        color: isOutOfStock
                            ? Colors.red.shade700
                            : Colors.orange.shade800,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: isOutOfStock
                      ? Colors.red.shade50
                      : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isOutOfStock ? 'RUPTURE' : 'ALERTE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isOutOfStock
                        ? Colors.red.shade700
                        : Colors.orange.shade800,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _emptyState(IconData icon, String title, String description) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Mouvements de stock',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.history), text: 'Historique'),
            Tab(icon: Icon(Icons.warning_amber), text: 'Alertes'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: TabBarView(
                controller: _tabController,
                children: [
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 15),
                      _buildSummaryCards(),
                      const SizedBox(height: 20),
                      const Text(
                        'Historique des mouvements',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildMovementFilters(),
                      const SizedBox(height: 14),
                      _buildMovementList(),
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 15),
                      _buildSummaryCards(),
                      const SizedBox(height: 20),
                      const Text(
                        'Alertes de stock',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildAlertsList(),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}
