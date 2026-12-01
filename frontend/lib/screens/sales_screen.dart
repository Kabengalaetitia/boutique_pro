import 'package:material_ui/material_ui.dart';

import '../services/product_service.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  static const Color primaryColor = Color(0xFF1E3A8A);
  static const Color backgroundColor = Color(0xFFF1F5F9);

  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _products = [];
  final Map<int, Map<String, dynamic>> _cart = {};

  bool _isLoading = true;
  bool _isCheckingOut = false;

  String _modePaiement = 'ESPECES';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _toMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return {};
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _integer(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _money(dynamic value) {
    return _number(value).toStringAsFixed(2);
  }

  double get _total {
    double total = 0;

    for (final item in _cart.values) {
      total += _number(item['prix_vente']) * _integer(item['quantite']);
    }

    return total;
  }

  int get _totalArticles {
    return _cart.values.fold(
      0,
      (total, item) => total + _integer(item['quantite']),
    );
  }

  Future<void> _loadProducts({String? search}) async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await ProductService.fetchProducts(search: search);

      if (!mounted) return;

      setState(() {
        _products = result
            .map((item) => _toMap(item))
            .where((item) => item.isNotEmpty)
            .toList();

        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Impossible de charger les produits : $e';
      });
    }
  }

  int _stockDisponible(int produitId) {
    final product = _products.firstWhere(
      (item) => _integer(item['id']) == produitId,
      orElse: () => {},
    );

    return _integer(product['stock_actuel']);
  }

  void _addToCart(Map<String, dynamic> product) {
    final id = _integer(product['id']);
    final stock = _integer(product['stock_actuel']);

    if (id <= 0) {
      _showMessage('Identifiant du produit invalide.');
      return;
    }

    if (stock <= 0) {
      _showMessage('Ce produit est actuellement en rupture de stock.');
      return;
    }

    final currentQuantity = _integer(_cart[id]?['quantite']);

    if (currentQuantity >= stock) {
      _showMessage('La quantité demandée dépasse le stock disponible.');
      return;
    }

    setState(() {
      _cart[id] = {...product, 'quantite': currentQuantity + 1};
    });
  }

  void _changeQuantity(int id, int difference) {
    final item = _cart[id];
    if (item == null) return;

    final newQuantity = _integer(item['quantite']) + difference;
    final stock = _stockDisponible(id);

    if (newQuantity <= 0) {
      setState(() => _cart.remove(id));
      return;
    }

    if (newQuantity > stock) {
      _showMessage('Stock disponible : $stock unité(s).');
      return;
    }

    setState(() {
      item['quantite'] = newQuantity;
    });
  }

  void _removeFromCart(int id) {
    setState(() => _cart.remove(id));
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) {
      _showMessage('Votre panier est vide.');
      return;
    }

    setState(() => _isCheckingOut = true);

    final items = _cart.entries.map((entry) {
      return {
        'produit_id': entry.key,
        'quantite': _integer(entry.value['quantite']),
      };
    }).toList();

    final result = await ProductService.checkoutSale(
      items: items,
      modePaiement: _modePaiement,
    );

    if (!mounted) return;

    setState(() => _isCheckingOut = false);

    if (result['success'] != true) {
      _showMessage(result['message']?.toString() ?? 'La vente a échoué.');
      return;
    }

    final recu = _toMap(result['recu']);

    setState(() {
      _cart.clear();
    });

    await _loadProducts(search: _searchController.text.trim());

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 10),
              Expanded(child: Text('Vente enregistrée')),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(child: _buildReceiptContent(recu)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildReceiptContent(Map<String, dynamic> recu) {
    final articles = recu['articles'] is List
        ? recu['articles'] as List
        : <dynamic>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(
          child: Text(
            'BOUTIQUE PRO',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: primaryColor,
            ),
          ),
        ),
        const SizedBox(height: 5),
        const Center(child: Text('Reçu de vente')),
        const Divider(height: 25),
        _receiptLine('Facture', recu['numero_facture'] ?? 'Non disponible'),
        _receiptLine('Date', recu['date'] ?? 'Non disponible'),
        _receiptLine('Paiement', recu['mode_paiement'] ?? 'Non disponible'),
        const Divider(height: 25),
        const Text(
          'Articles vendus',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...articles.map((element) {
          final article = _toMap(element);

          return Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(article['nom']?.toString() ?? 'Produit'),
                Text(
                  '${article['quantite'] ?? 0} × '
                  '${_money(article['prix_unitaire'])} = '
                  '${_money(article['sous_total'])}',
                  style: const TextStyle(color: Colors.black54),
                ),
              ],
            ),
          );
        }),
        const Divider(height: 25),
        _receiptLine(
          'TOTAL À PAYER',
          _money(recu['total_a_payer']),
          bold: true,
        ),
        const SizedBox(height: 12),
        const Center(
          child: Text(
            'Merci pour votre achat !',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _receiptLine(String label, dynamic value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value.toString(),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final id = _integer(product['id']);
    final stock = _integer(product['stock_actuel']);
    final quantityInCart = _integer(_cart[id]?['quantite']);

    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.blue.shade50,
          child: const Icon(Icons.inventory_2_outlined, color: primaryColor),
        ),
        title: Text(
          product['nom']?.toString() ?? 'Produit sans nom',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          'Prix : ${_money(product['prix_vente'])}  •  Stock : $stock',
        ),
        trailing: IconButton(
          tooltip: 'Ajouter au panier',
          onPressed: stock <= quantityInCart ? null : () => _addToCart(product),
          icon: const Icon(Icons.add_shopping_cart, color: primaryColor),
        ),
      ),
    );
  }

  Widget _buildCartItem(int id, Map<String, dynamic> item) {
    final quantity = _integer(item['quantite']);
    final price = _number(item['prix_vente']);
    final subtotal = price * quantity;

    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item['nom']?.toString() ?? 'Produit',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Retirer du panier',
                  onPressed: () => _removeFromCart(id),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
            Text('${_money(price)} × $quantity = ${_money(subtotal)}'),
            Row(
              children: [
                IconButton(
                  onPressed: () => _changeQuantity(id, -1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  '$quantity',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: () => _changeQuantity(id, 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                const Spacer(),
                Text(
                  'Stock : ${_stockDisponible(id)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCart() {
    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.shopping_cart_outlined, color: primaryColor),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Panier de vente',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                Text('$_totalArticles article(s)'),
              ],
            ),
            const Divider(height: 24),
            if (_cart.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Votre panier est vide.\nAjoutez des produits pour commencer.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ..._cart.entries.map(
                (entry) => _buildCartItem(entry.key, entry.value),
              ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TOTAL À PAYER',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  _money(_total),
                  style: const TextStyle(
                    color: primaryColor,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Mode de paiement',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 7),
            DropdownButtonFormField<String>(
              initialValue: _modePaiement,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              items: const [
                DropdownMenuItem(value: 'ESPECES', child: Text('Espèces')),
                DropdownMenuItem(
                  value: 'MOBILE_MONEY',
                  child: Text('Mobile Money'),
                ),
                DropdownMenuItem(value: 'CARTE', child: Text('Carte bancaire')),
                DropdownMenuItem(value: 'AUTRE', child: Text('Autre')),
              ],
              onChanged: _isCheckingOut
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _modePaiement = value);
                      }
                    },
            ),
            const SizedBox(height: 17),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _cart.isEmpty || _isCheckingOut ? null : _checkout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _isCheckingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.point_of_sale),
                label: Text(
                  _isCheckingOut ? 'Enregistrement...' : 'Valider la vente',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Encaissement des ventes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadProducts(search: _searchController.text.trim()),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Nouvelle vente',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Sélectionnez les produits, constituez le panier et encaissez.',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (value) => _loadProducts(search: value),
                    decoration: InputDecoration(
                      hintText: 'Rechercher un produit...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        tooltip: 'Rechercher',
                        onPressed: () => _loadProducts(
                          search: _searchController.text.trim(),
                        ),
                        icon: const Icon(Icons.arrow_forward),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Produits disponibles',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.all(25),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_errorMessage != null)
                    Center(
                      child: Column(
                        children: [
                          Text(_errorMessage!),
                          TextButton(
                            onPressed: () => _loadProducts(),
                            child: const Text('Réessayer'),
                          ),
                        ],
                      ),
                    )
                  else if (_products.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: Text('Aucun produit trouvé.')),
                    )
                  else
                    ..._products.map(_buildProductCard),
                  const SizedBox(height: 20),
                  _buildCart(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
