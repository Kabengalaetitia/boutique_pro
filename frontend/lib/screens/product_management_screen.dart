
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';

import '../services/product_service.dart';

class ProductManagementScreen extends StatefulWidget {
  const ProductManagementScreen({super.key});

  @override
  State<ProductManagementScreen> createState() =>
      _ProductManagementScreenState();
}

class _ProductManagementScreenState extends State<ProductManagementScreen> {
  bool _loading = true;
  bool _saving = false;

  List<dynamic> _products = [];
  List<dynamic> _categories = [];

  String _search = '';
  int? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  // =====================================================
  // CHARGEMENT DES PRODUITS ET CATÉGORIES
  // =====================================================

  Future<void> _loadData() async {
    setState(() => _loading = true);

    try {
      final results = await Future.wait([
        ProductService.fetchProducts(),
        ProductService.fetchCategories(),
      ]);

      if (!mounted) return;

      setState(() {
        _products = results[0];
        _categories = results[1];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);
      _showMessage('Erreur de chargement : $e', error: true);
    }
  }

  // =====================================================
  // FILTRAGE LOCAL
  // =====================================================

  List<dynamic> get _filteredProducts {
    return _products.where((product) {
      final name = (product['nom'] ?? '').toString().toLowerCase();
      final code = (product['code_reference'] ?? '').toString().toLowerCase();

      final matchesSearch =
          name.contains(_search.toLowerCase()) ||
          code.contains(_search.toLowerCase());

      final matchesCategory = _selectedCategory == null ||
          product['categorie_id'].toString() ==
              _selectedCategory.toString();

      return matchesSearch && matchesCategory;
    }).toList();
  }

  void _showMessage(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            error ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  // =====================================================
  // SÉLECTION D'UNE IMAGE DEPUIS L'ORDINATEUR
  // Compatible file_picker 13.4.1
  // =====================================================

  Future<void> _pickProductImage(
    void Function(void Function()) setDialogState,
    void Function(String, {bool error}) showMessage,
    Function(PlatformFile?) setSelectedImage,
    Function(Uint8List?) setSelectedImageBytes,
  ) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.image,
      );

      // L'utilisateur a annulé la sélection.
      if (file == null) return;

      final bytes = await file.readAsBytes();

      if (bytes.isEmpty) {
        showMessage(
          'Impossible de lire cette image.',
          error: true,
        );
        return;
      }

      // Limite de 5 Mo, identique au backend.
      if (bytes.length > 5 * 1024 * 1024) {
        showMessage(
          'L’image dépasse la limite autorisée de 5 Mo.',
          error: true,
        );
        return;
      }

      setDialogState(() {
        setSelectedImage(file);
        setSelectedImageBytes(bytes);
      });
    } catch (e) {
      showMessage(
        'Erreur lors de la sélection de l’image : $e',
        error: true,
      );
    }
  }

  // =====================================================
  // FORMULAIRE AJOUT / MODIFICATION
  // =====================================================

  Future<void> _openProductForm({
    Map<String, dynamic>? product,
  }) async {
    final isEditing = product != null;

    final formKey = GlobalKey<FormState>();

    final nomController = TextEditingController(
      text: product?['nom']?.toString() ?? '',
    );

    final codeController = TextEditingController(
      text: product?['code_reference']?.toString() ?? '',
    );

    final achatController = TextEditingController(
      text: product?['prix_achat']?.toString() ?? '',
    );

    final venteController = TextEditingController(
      text: product?['prix_vente']?.toString() ?? '',
    );

    final stockController = TextEditingController(text: '0');

    final seuilController = TextEditingController(
      text: product?['seuil_alerte']?.toString() ?? '5',
    );

    final descriptionController = TextEditingController(
      text: product?['description']?.toString() ?? '',
    );

    final imageController = TextEditingController(
      text: product?['adresse_image']?.toString() ?? '',
    );

    PlatformFile? selectedImage;
    Uint8List? selectedImageBytes;

    int? categoryId = product == null
        ? null
        : int.tryParse(product['categorie_id'].toString());

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: !_saving,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                isEditing ? 'Modifier le produit' : 'Nouveau produit',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _textField(
                          nomController,
                          'Nom du produit',
                          icon: Icons.inventory_2_outlined,
                        ),

                        _textField(
                          codeController,
                          'Code de référence',
                          icon: Icons.qr_code,
                        ),

                        const SizedBox(height: 12),

                        DropdownButtonFormField<int>(
                          initialValue: categoryId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Catégorie',
                            prefixIcon: Icon(Icons.category_outlined),
                            border: OutlineInputBorder(),
                          ),
                          items: _categories.map((category) {
                            return DropdownMenuItem<int>(
                              value: int.parse(
                                category['id'].toString(),
                              ),
                              child: Text(
                                category['nom'].toString(),
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            categoryId = value;
                          },
                          validator: (value) => value == null
                              ? 'Choisissez une catégorie'
                              : null,
                        ),

                        const SizedBox(height: 12),

                        _textField(
                          achatController,
                          'Prix d’achat',
                          icon: Icons.shopping_cart_outlined,
                          numeric: true,
                        ),

                        _textField(
                          venteController,
                          'Prix de vente',
                          icon: Icons.sell_outlined,
                          numeric: true,
                        ),

                        if (!isEditing)
                          _textField(
                            stockController,
                            'Stock initial',
                            icon: Icons.warehouse_outlined,
                            numeric: true,
                            integer: true,
                          ),

                        _textField(
                          seuilController,
                          'Seuil d’alerte',
                          icon: Icons.warning_amber_outlined,
                          numeric: true,
                          integer: true,
                        ),

                        _textField(
                          descriptionController,
                          'Description (facultative)',
                          icon: Icons.description_outlined,
                          maxLines: 3,
                          requiredField: false,
                        ),

                        _textField(
                          imageController,
                          'Adresse URL de l’image (facultative)',
                          icon: Icons.link,
                          requiredField: false,
                        ),

                        const SizedBox(height: 8),

                        // SÉLECTION DE L'IMAGE
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () async {
                                    await _pickProductImage(
                                      setDialogState,
                                      _showMessage,
                                      (file) {
                                        selectedImage = file;
                                      },
                                      (bytes) {
                                        selectedImageBytes = bytes;
                                      },
                                    );
                                  },
                            icon: const Icon(Icons.upload_file),
                            label: const Text(
                              'Choisir une image depuis l’ordinateur',
                            ),
                          ),
                        ),

                        // APERÇU DE L'IMAGE
                        if (selectedImageBytes != null) ...[
                          const SizedBox(height: 12),

                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              selectedImageBytes!,
                              height: 150,
                              width: double.infinity,
                              fit: BoxFit.contain,
                            ),
                          ),

                          const SizedBox(height: 6),

                          Text(
                            selectedImage!.name,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),

                          TextButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                selectedImage = null;
                                selectedImageBytes = null;
                              });
                            },
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                            label: const Text(
                              'Retirer cette image',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              actions: [
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.pop(dialogContext, false),
                  child: const Text('Annuler'),
                ),

                FilledButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          final achat = double.tryParse(
                            achatController.text.trim(),
                          );

                          final vente = double.tryParse(
                            venteController.text.trim(),
                          );

                          final stock = int.tryParse(
                            stockController.text.trim(),
                          );

                          final seuil = int.tryParse(
                            seuilController.text.trim(),
                          );

                          if (achat == null ||
                              vente == null ||
                              (stock == null && !isEditing) ||
                              seuil == null ||
                              achat < 0 ||
                              vente < achat ||
                              (stock != null && stock < 0) ||
                              seuil < 0) {
                            _showMessage(
                              'Vérifiez les prix, le stock et le seuil.',
                              error: true,
                            );
                            return;
                          }

                          setState(() => _saving = true);
                          setDialogState(() {});

                          try {
                            // ENVOI DE L'IMAGE AU SERVEUR
                            if (selectedImage != null) {
                              final uploadResult =
                                  await ProductService.uploadProductImage(
                                selectedImage!,
                              );

                              if (uploadResult['success'] != true) {
                                if (!mounted) return;

                                setState(() => _saving = false);

                                _showMessage(
                                  uploadResult['message'] ??
                                      'Impossible d’envoyer l’image.',
                                  error: true,
                                );

                                setDialogState(() {});
                                return;
                              }

                              imageController.text =
                                  uploadResult['image'].toString();
                            }

                            // AJOUT OU MODIFICATION DU PRODUIT
                            Map<String, dynamic> result;

                            if (isEditing) {
                              result = await ProductService.updateProduct(
                                id: int.parse(
                                  product['id'].toString(),
                                ),
                                nom: nomController.text,
                                codeReference: codeController.text,
                                categorieId: categoryId!,
                                prixAchat: achat,
                                prixVente: vente,
                                seuilAlerte: seuil,
                                description: descriptionController.text,
                                adresseImage: imageController.text,
                              );
                            } else {
                              result = await ProductService.createProduct(
                                nom: nomController.text,
                                codeReference: codeController.text,
                                categorieId: categoryId!,
                                prixAchat: achat,
                                prixVente: vente,
                                stockActuel: stock!,
                                seuilAlerte: seuil,
                                description: descriptionController.text,
                                adresseImage: imageController.text,
                              );
                            }

                            if (!mounted) return;

                            setState(() => _saving = false);

                            if (result['success'] == true) {
                              if (!dialogContext.mounted) return;

                              Navigator.pop(dialogContext, true);
                            } else {
                              _showMessage(
                                result['message'] ??
                                    'Une erreur est survenue.',
                                error: true,
                              );

                              setDialogState(() {});

                            }
                          } catch (e) {
                            if (!mounted) return;

                            setState(() => _saving = false);

                            _showMessage(
                              'Erreur lors de l’enregistrement : $e',
                              error: true,
                            );

                            setDialogState(() {});
                          }
                        },
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _saving ? 'Enregistrement...' : 'Enregistrer',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nomController.dispose();
    codeController.dispose();
    achatController.dispose();
    venteController.dispose();
    stockController.dispose();
    seuilController.dispose();
    descriptionController.dispose();
    imageController.dispose();

    if (saved == true && mounted) {
      _showMessage(
        isEditing
            ? 'Produit modifié avec succès.'
            : 'Produit ajouté avec succès.',
      );

      await _loadData();
    }
  }

  // =====================================================
  // CHAMP DE FORMULAIRE
  // =====================================================

  Widget _textField(
    TextEditingController controller,
    String label, {
    IconData? icon,
    bool numeric = false,
    bool integer = false,
    bool requiredField = true,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon == null ? null : Icon(icon),
          border: const OutlineInputBorder(),
        ),
        validator: (value) {
          final text = value?.trim() ?? '';

          if (requiredField && text.isEmpty) {
            return 'Ce champ est obligatoire';
          }

          if (text.isNotEmpty && numeric) {
            final number =
                integer ? int.tryParse(text) : double.tryParse(text);

            if (number == null || number < 0) {
              return 'Valeur numérique invalide';
            }
          }

          return null;
        },
      ),
    );
  }

  // =====================================================
  // CONFIRMATION ET SUPPRESSION
  // =====================================================

  Future<void> _deleteProduct(
    Map<String, dynamic> product,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer le produit ?'),
        content: Text(
          'Voulez-vous vraiment supprimer "${product['nom']}" ?\n\n'
          'Cette opération peut être refusée si le produit possède déjà '
          'un historique de ventes ou de mouvements de stock.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final result = await ProductService.deleteProduct(
      int.parse(product['id'].toString()),
    );

    if (!mounted) return;

    if (result['success'] == true) {
      _showMessage('Produit supprimé avec succès.');
      await _loadData();
    } else {
      _showMessage(
        result['message'] ?? 'Suppression impossible.',
        error: true,
      );
    }
  }

  // =====================================================
  // CARTE PRODUIT
  // =====================================================

  Widget _buildProductCard(
    Map<String, dynamic> product,
  ) {
    final stock =
        int.tryParse(product['stock_actuel']?.toString() ?? '0') ?? 0;

    final seuil =
        int.tryParse(product['seuil_alerte']?.toString() ?? '5') ?? 5;

    final lowStock = stock <= seuil;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFFEFF6FF),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: Color(0xFF1E3A8A),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product['nom']?.toString() ?? 'Produit',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),

                      Text(
                        product['code_reference']?.toString() ?? '',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') {
                      _openProductForm(product: product);
                    } else if (value == 'delete') {
                      _deleteProduct(product);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Modifier'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        title: Text('Supprimer'),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const Divider(height: 24),

            Wrap(
              spacing: 18,
              runSpacing: 12,
              children: [
                _infoItem(
                  'Catégorie',
                  product['categorie_nom']?.toString() ?? 'Non définie',
                ),

                _infoItem(
                  'Prix d’achat',
                  '${product['prix_achat'] ?? 0}',
                ),

                _infoItem(
                  'Prix de vente',
                  '${product['prix_vente'] ?? 0}',
                ),

                _infoItem(
                  'Stock',
                  '$stock unité(s)',
                  color: lowStock ? Colors.red : Colors.green,
                ),
              ],
            ),

            if (lowStock) ...[
              const SizedBox(height: 12),

              const Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.red,
                    size: 18,
                  ),

                  SizedBox(width: 6),

                  Text(
                    'Stock faible ou critique',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w600,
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

  Widget _infoItem(
    String label,
    String value, {
    Color? color,
  }) {
    return SizedBox(
      width: 135,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),

          const SizedBox(height: 3),

          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: color ?? const Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // INTERFACE PRINCIPALE
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final products = _filteredProducts;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),

      appBar: AppBar(
        title: const Text(
          'Gestion des produits',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _categories.isEmpty
            ? () => _showMessage(
                  'Aucune catégorie disponible. Vérifiez votre API.',
                  error: true,
                )
            : () => _openProductForm(),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nouveau produit'),
      ),

      body: _loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          color: Color(0xFF1E3A8A),
                          size: 30,
                        ),

                        const SizedBox(width: 12),

                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Catalogue des produits',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),

                              Text(
                                '${_products.length} produit(s) enregistré(s)',
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  TextField(
                    onChanged: (value) {
                      setState(() => _search = value);
                    },
                    decoration: InputDecoration(
                      hintText:
                          'Rechercher un produit ou une référence...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  DropdownButtonFormField<int?>(
                    initialValue: _selectedCategory,
                    decoration: InputDecoration(
                      labelText: 'Filtrer par catégorie',
                      prefixIcon: const Icon(Icons.filter_list),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Toutes les catégories'),
                      ),

                      ..._categories.map((category) {
                        return DropdownMenuItem<int?>(
                          value: int.parse(
                            category['id'].toString(),
                          ),
                          child: Text(
                            category['nom'].toString(),
                          ),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() => _selectedCategory = value);
                    },
                  ),

                  const SizedBox(height: 20),

                  if (products.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(30),
                      child: Column(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 55,
                            color: Colors.grey,
                          ),

                          SizedBox(height: 12),

                          Text(
                            'Aucun produit trouvé.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  else
                    ...products.map(
                      (product) => _buildProductCard(
                        Map<String, dynamic>.from(product),
                      ),
                    ),

                  const SizedBox(height: 90),
                ],
              ),
            ),
    );
  }
}
