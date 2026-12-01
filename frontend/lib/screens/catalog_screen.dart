
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/product_service.dart';
import 'login_screen.dart';

class CatalogScreen extends StatefulWidget {
  final bool isAdmin;

  const CatalogScreen({
    super.key,
    this.isAdmin = false,
  });

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  bool _isLoading = true;
  List<dynamic> _products = [];
  List<dynamic> _categories = [];

  int _selectedCategoryId = 0;
  final TextEditingController _searchController =
      TextEditingController();

  // Panier : {produit_id: {product: produit, quantity: quantité}}
  final Map<int, Map<String, dynamic>> _cart = {};

  // Symbole monétaire à adapter à la monnaie utilisée par la boutique.
  static const String _currencySymbol = '\$';

  int _toInt(dynamic value, {int defaultValue = 0}) {
    if (value == null) return defaultValue;
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? defaultValue;
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // =====================================================
  // CHARGEMENT DES CATÉGORIES ET DES PRODUITS
  // =====================================================

  Future<void> _loadInitialData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    final results = await Future.wait([
      ProductService.fetchCategories(),
      ProductService.fetchProducts(),
    ]);

    if (!mounted) return;

    setState(() {
      _categories = results[0];
      _products = results[1];
      _isLoading = false;
    });
  }

  // =====================================================
  // RECHERCHE ET FILTRAGE DES PRODUITS
  // =====================================================

  Future<void> _filterProducts() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    final prods = await ProductService.fetchProducts(
      search: _searchController.text.trim(),
      categoryId: _selectedCategoryId,
    );

    if (!mounted) return;

    setState(() {
      _products = prods;
      _isLoading = false;
    });
  }

  // =====================================================
  // AJOUTER UN PRODUIT AU PANIER
  // Table Produits : id, nom, stock_actuel
  // =====================================================

  void _addToCart(dynamic product) {
    final int id = _toInt(product['id']);
    final int stockDispo = _toInt(product['stock_actuel']);
    final int currentInCart =
        _toInt(_cart[id]?['quantity']);

    if (id <= 0 || stockDispo <= 0) {
      return;
    }

    if (currentInCart >= stockDispo) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Stock maximum atteint pour ${product['nom']} '
            '($stockDispo disponible(s)).',
          ),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      return;
    }

    setState(() {
      if (_cart.containsKey(id)) {
        _cart[id]!['quantity'] = currentInCart + 1;
      } else {
        _cart[id] = {
          'product': product,
          'quantity': 1,
        };
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product['nom']} ajouté au panier'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  // =====================================================
  // CALCUL DU TOTAL DU PANIER
  // =====================================================

  double _getCartTotal() {
    double total = 0;

    for (final item in _cart.values) {
      final product = item['product'];
      final prix = _toDouble(product['prix_vente']);
      final quantite = _toInt(item['quantity']);

      total += prix * quantite;
    }

    return total;
  }

  int _getCartItemCount() {
    int count = 0;

    for (final item in _cart.values) {
      count += _toInt(item['quantity']);
    }

    return count;
  }

  // =====================================================
  // MODIFIER LA QUANTITÉ DANS LE PANIER
  // =====================================================

  void _changeCartQuantity(int productId, int change) {
    final item = _cart[productId];

    if (item == null) return;

    final product = item['product'];
    final currentQuantity = _toInt(item['quantity']);
    final stock = _toInt(product['stock_actuel']);

    final newQuantity = currentQuantity + change;

    if (newQuantity > stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Stock disponible insuffisant.'),
        ),
      );
      return;
    }

    setState(() {
      if (newQuantity <= 0) {
        _cart.remove(productId);
      } else {
        _cart[productId]!['quantity'] = newQuantity;
      }
    });
  }

  // =====================================================
  // OUVRIR LE PANIER
  // =====================================================

  void _openCartModal() {
    String modePaiement = 'ESPECES';
    bool isCheckingOut = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return SizedBox(
              height: MediaQuery.of(context).size.height * 0.80,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // EN-TÊTE DU PANIER
                    Row(
                      mainAxisAlignment:
                          MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.shopping_bag_outlined,
                              color: Color(0xFF1E3A8A),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Mon Panier (${_getCartItemCount()} articles)',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),

                    const Divider(),

                    // LISTE DES ARTICLES
                    Expanded(
                      child: _cart.isEmpty
                          ? const Center(
                              child: Text(
                                'Votre panier est vide',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 16,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: _cart.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final entry =
                                    _cart.entries.elementAt(index);

                                final product =
                                    entry.value['product'];

                                final quantity = _toInt(
                                  entry.value['quantity'],
                                );

                                final price = _toDouble(
                                  product['prix_vente'],
                                );

                                final stock = _toInt(
                                  product['stock_actuel'],
                                );

                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    product['nom']?.toString() ?? '',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${price.toStringAsFixed(2)} '
                                    '$_currencySymbol × $quantity = '
                                    '${(price * quantity).toStringAsFixed(2)} '
                                    '$_currencySymbol',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                          size: 20,
                                        ),
                                        onPressed: () {
                                          _changeCartQuantity(
                                            entry.key,
                                            -1,
                                          );
                                          setModalState(() {});
                                        },
                                      ),
                                      Text(
                                        '$quantity',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.add_circle_outline,
                                          size: 20,
                                        ),
                                        onPressed: quantity < stock
                                            ? () {
                                                _changeCartQuantity(
                                                  entry.key,
                                                  1,
                                                );
                                                setModalState(() {});
                                              }
                                            : null,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),

                    if (_cart.isNotEmpty) ...[
                      const Divider(),

                      const Text(
                        'Mode de paiement :',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 6),

                      DropdownButtonFormField<String>(
                        initialValue: modePaiement,
                        decoration: InputDecoration(
                          contentPadding:
                              const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'ESPECES',
                            child: Text('Espèces'),
                          ),
                          DropdownMenuItem(
                            value: 'CARTE',
                            child: Text('Carte bancaire'),
                          ),
                          DropdownMenuItem(
                            value: 'MOBILE_MONEY',
                            child: Text('Mobile Money'),
                          ),
                          DropdownMenuItem(
                            value: 'AUTRE',
                            child: Text('Autre'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setModalState(() {
                              modePaiement = value;
                            });
                          }
                        },
                      ),

                      const SizedBox(height: 12),

                      // TOTAL
                      Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total :',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${_getCartTotal().toStringAsFixed(2)} '
                            '$_currencySymbol',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // VALIDATION DE LA VENTE
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              const Color(0xFF1E3A8A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: isCheckingOut
                            ? null
                            : () async {
                                if (_cart.isEmpty) return;

                                setModalState(() {
                                  isCheckingOut = true;
                                });

                                try {
                                  // Envoyer uniquement les IDs
                                  // et les quantités.
                                  final itemsList =
                                      _cart.entries.map((entry) {
                                    return {
                                      'produit_id': entry.key,
                                      'quantite': _toInt(
                                        entry.value['quantity'],
                                      ),
                                    };
                                  }).toList();

                                  // Récupérer la session
                                  final session =
                                      await AuthService.getSession();

                                  final role =
                                      session['role']?.toString();

                                  final sessionId =
                                      _toInt(session['id']);

                                  // Un client connecté est associé
                                  // à sa vente. Pour un admin,
                                  // client_id reste null si aucun
                                  // client n'est sélectionné.
                                  final int? clientId =
                                      role == 'client' &&
                                              sessionId > 0
                                          ? sessionId
                                          : null;

                                  final result =
                                      await ProductService.checkoutSale(
                                    items: itemsList,
                                    modePaiement: modePaiement,
                                    clientId: clientId,
                                  );

                                  if (!modalContext.mounted) return;

                                  setModalState(() {
                                    isCheckingOut = false;
                                  });

                                  if (!mounted) return;

                                  if (result['success'] == true) {
                                    Navigator.of(ctx).pop();

                                    setState(() {
                                      _cart.clear();
                                    });

                                    await _filterProducts();

                                    if (!mounted) return;

                                    showDialog(
                                      context: context,
                                      builder: (dialogContext) =>
                                          AlertDialog(
                                        title: const Row(
                                          children: [
                                            Icon(
                                              Icons.check_circle,
                                              color: Colors.green,
                                            ),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Vente enregistrée !',
                                              ),
                                            ),
                                          ],
                                        ),
                                        content: Text(
                                          result['message'] ??
                                              'La vente a été enregistrée avec succès.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () {
                                              Navigator.of(
                                                dialogContext,
                                              ).pop();
                                            },
                                            child: const Text('OK'),
                                          ),
                                        ],
                                      ),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          result['message'] ??
                                              'Erreur lors de la validation.',
                                        ),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (!modalContext.mounted) return;

                                  setModalState(() {
                                    isCheckingOut = false;
                                  });

                                  if (!mounted) return;

                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Une erreur est survenue pendant la vente.',
                                      ),
                                      backgroundColor: Colors.red,
                                    ),
                                  );

                                  debugPrint(
                                    'Erreur de vente : $e',
                                  );
                                }
                              },
                        child: isCheckingOut
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Valider et encaisser',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // =====================================================
  // DÉCONNEXION
  // =====================================================

  Future<void> _logout() async {
    await AuthService.logout();

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(),
      ),
      (route) => false,
    );
  }

  // =====================================================
  // CONSTRUCTION DE L'INTERFACE
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),

      appBar: AppBar(
        title: Text(
          widget.isAdmin
              ? 'Catalogue & Encaissement (Admin)'
              : 'Boutique Pro',
        ),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
        elevation: 2,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadInitialData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),

      body: Column(
        children: [
          // RECHERCHE
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un produit...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _filterProducts();
                        },
                      )
                    : null,
                contentPadding:
                    const EdgeInsets.symmetric(
                  vertical: 0,
                  horizontal: 16,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                filled: true,
                fillColor: Colors.white,
              ),
              onChanged: (_) {
                setState(() {});
              },
              onSubmitted: (_) => _filterProducts(),
            ),
          ),

          // FILTRE PAR CATÉGORIE
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
              ),
              children: [
                ChoiceChip(
                  label: const Text('Tous'),
                  selected: _selectedCategoryId == 0,
                  onSelected: (_) {
                    setState(() {
                      _selectedCategoryId = 0;
                    });
                    _filterProducts();
                  },
                ),

                const SizedBox(width: 8),

                ..._categories.map((category) {
                  final int id = _toInt(category['id']);
                  final String name =
                      category['nom']?.toString() ?? '';

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      selected: _selectedCategoryId == id,
                      onSelected: (_) {
                        setState(() {
                          _selectedCategoryId = id;
                        });
                        _filterProducts();
                      },
                    ),
                  );
                }),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // GRILLE DES PRODUITS
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(),
                  )
                : _products.isEmpty
                    ? const Center(
                        child: Text(
                          'Aucun produit trouvé',
                          style: TextStyle(
                            color: Colors.grey,
                            fontSize: 16,
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _filterProducts,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final int columns =
                                constraints.maxWidth > 700
                                    ? 4
                                    : constraints.maxWidth > 450
                                        ? 3
                                        : 2;

                            return GridView.builder(
                              padding: const EdgeInsets.all(16),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 0.72,
                              ),
                              itemCount: _products.length,
                              itemBuilder: (context, index) {
                                final product = _products[index];

                                // Colonnes de la table Produits
                                final int stock =
                                    _toInt(product['stock_actuel']);

                                final int threshold =
                                    _toInt(
                                  product['seuil_alerte'],
                                  defaultValue: 5,
                                );

                                final double price =
                                    _toDouble(product['prix_vente']);

                                Color badgeColor = Colors.green;
                                String badgeText =
                                    'En stock ($stock)';

                                if (stock == 0) {
                                  badgeColor = Colors.red;
                                  badgeText = 'Rupture';
                                } else if (stock <= threshold) {
                                  badgeColor = Colors.orange;
                                  badgeText = 'Faible ($stock)';
                                }

                                return Card(
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(12),
                                  ),
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // IMAGE DU PRODUIT
                                        Expanded(
                                          child: Container(
                                            width: double.infinity,
                                            decoration: BoxDecoration(
                                              color: Colors
                                                  .blueGrey.shade50,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                8,
                                              ),
                                            ),
                                            child: _buildProductImage(
                                              product['adresse_image'],
                                            ),
                                          ),
                                        ),

                                        const SizedBox(height: 8),

                                        // ÉTAT DU STOCK
                                        Container(
                                          padding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: badgeColor
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight:
                                                  FontWeight.bold,
                                              color: badgeColor,
                                            ),
                                          ),
                                        ),

                                        const SizedBox(height: 4),

                                        // NOM
                                        Text(
                                          product['nom']?.toString() ??
                                              '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                          maxLines: 1,
                                          overflow:
                                              TextOverflow.ellipsis,
                                        ),

                                        const SizedBox(height: 2),

                                        // PRIX
                                        Text(
                                          '${price.toStringAsFixed(2)} '
                                          '$_currencySymbol',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: Color(0xFF1E3A8A),
                                          ),
                                        ),

                                        const SizedBox(height: 6),

                                        // AJOUTER AU PANIER
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton.icon(
                                            icon: const Icon(
                                              Icons.add_shopping_cart,
                                              size: 14,
                                            ),
                                            label: const Text(
                                              'Ajouter',
                                              style: TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 6,
                                              ),
                                              backgroundColor:
                                                  const Color(0xFF1E3A8A),
                                              foregroundColor:
                                                  Colors.white,
                                              shape:
                                                  RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  6,
                                                ),
                                              ),
                                            ),
                                            onPressed: stock > 0
                                                ? () =>
                                                    _addToCart(product)
                                                : null,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),

      // BOUTON PANIER
      floatingActionButton:
          FloatingActionButton.extended(
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.shopping_cart),
        label: Text(
          'Panier (${_getCartItemCount()})',
        ),
        onPressed: _openCartModal,
      ),
    );
  }

  // =====================================================
  // CONSTRUCTION DE L'ADRESSE ET AFFICHAGE DE L'IMAGE
  // =====================================================

  // =====================================================
  // CONSTRUCTION DE L'ADRESSE ET AFFICHAGE DE L'IMAGE
  // =====================================================

  String _resolveProductImageUrl(dynamic imageAddress) {
    final String imageUrl =
        imageAddress?.toString().trim() ?? '';

    if (imageUrl.isEmpty) return '';

    // Conserver les images provenant d'Internet.
    if (imageUrl.startsWith('http://') ||
        imageUrl.startsWith('https://')) {
      return imageUrl;
    }

    // Retirer /api de l'adresse de base.
    final String serverUrl =
        AuthService.baseUrl.replaceFirst(
      RegExp(r'/api/?$'),
      '',
    );

    // Transformer le chemin relatif en adresse complète.
    final String relativePath =
        imageUrl.replaceFirst(RegExp(r'^/+'), '');

    return '$serverUrl/$relativePath';
  }

  Widget _buildProductImage(dynamic imageAddress) {
    final String imageUrl =
        _resolveProductImageUrl(imageAddress);

    if (imageUrl.isEmpty) {
      return const Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: 40,
          color: Color(0xFF1E3A8A),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        imageUrl,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (context, error, stackTrace) {
          debugPrint(
            'Erreur de chargement image : $imageUrl',
          );
          debugPrint('Détail : $error');

          return const Center(
            child: Icon(
              Icons.inventory_2_outlined,
              size: 40,
              color: Color(0xFF1E3A8A),
            ),
          );
        },
      ),
    );
  }
}