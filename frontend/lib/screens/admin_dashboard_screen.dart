import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/dashboard_service.dart';
import 'login_screen.dart';
import 'product_management_screen.dart';
import 'expense_management_screen.dart';
import 'stock_management_screen.dart';
import 'sales_screen.dart';
import 'sales_history_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _isLoading = true;
  bool _isLoggingOut = false;

  String _adminNom = 'Administrateur';

  Map<String, dynamic> _stats = {};
  List<dynamic> _alerts = [];

  String? _errorMessage;

  static const Color primaryColor = Color(0xFF1E3A8A);
  static const Color backgroundColor = Color(0xFFF1F5F9);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  // =========================================================
  // CONVERSION SECURISEE EN MAP
  // =========================================================

  Map<String, dynamic> _toMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  // =========================================================
  // NORMALISATION DES STATISTIQUES
  // =========================================================

  Map<String, dynamic> _normalizeStats(dynamic response) {
    final root = _toMap(response);

    // Le service retourne normalement :
    // { success: true, data: { ...JSON du backend... } }
    final data = _toMap(root['data']);

    final nestedData = _toMap(data['data']);

    if (nestedData.isNotEmpty) {
      return nestedData;
    }

    if (data.isNotEmpty) {
      return data;
    }

    return root;
  }

  // =========================================================
  // LECTURE D'UNE STATISTIQUE DANS UN GROUPE
  // =========================================================

  String _getStat(
    String groupe,
    List<String> keys, {
    String valeurParDefaut = '0',
  }) {
    final groupData = _toMap(_stats[groupe]);

    for (final key in keys) {
      final value = groupData[key];

      if (value != null) {
        return _formatValue(value);
      }
    }

    return valeurParDefaut;
  }

  // =========================================================
  // CHARGEMENT DES DONNEES
  // =========================================================

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Récupération de la session administrateur.
      final session = await AuthService.getSession();

      if (!mounted) return;

      _adminNom = session['nom']?.toString() ?? 'Administrateur';

      // Récupération des statistiques.
      final statsRes = await DashboardService.fetchStats();

      if (!mounted) return;

      // Récupération des alertes.
      final alertsRes = await DashboardService.fetchStockAlerts();

      if (!mounted) return;

      if (statsRes['success'] == true) {
        final normalized = _normalizeStats(statsRes['data']);

        setState(() {
          _stats = normalized;
          _alerts = alertsRes;
          _isLoading = false;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _stats = {};
          _alerts = alertsRes;
          _isLoading = false;
          _errorMessage =
              statsRes['message']?.toString() ??
              'Impossible de récupérer les statistiques.';
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Erreur lors du chargement des données : $e';
      });
    }
  }

  // =========================================================
  // FORMATAGE DES VALEURS
  // =========================================================

  String _formatValue(dynamic value) {
    if (value == null) return '0';

    if (value is num) {
      return value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
    }

    return value.toString();
  }

  // =========================================================
  // DECONNEXION
  // =========================================================

  Future<void> _handleLogout() async {
    if (_isLoggingOut) return;

    setState(() {
      _isLoggingOut = true;
    });

    try {
      await AuthService.logout();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoggingOut = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur de déconnexion : $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // =========================================================
  // INTERFACE PRINCIPALE
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Boutique Pro - Administration',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 2,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser les statistiques',
            onPressed: _isLoading ? null : _loadData,
          ),
          IconButton(
            icon: _isLoggingOut
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.logout),
            tooltip: 'Se déconnecter',
            onPressed: _isLoggingOut ? null : _handleLogout,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryColor))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildWelcomeBanner(),

                        const SizedBox(height: 20),

                        if (_errorMessage != null) _buildErrorMessage(),

                        _buildSectionTitle(
                          'Indicateurs clés',
                          Icons.analytics_outlined,
                        ),

                        const SizedBox(height: 12),

                        _buildKpiGrid(),

                        const SizedBox(height: 24),

                        if (_alerts.isNotEmpty) ...[
                          _buildStockAlerts(),
                          const SizedBox(height: 24),
                        ],

                        _buildSectionTitle(
                          'Modules de gestion',
                          Icons.dashboard_customize_outlined,
                        ),

                        const SizedBox(height: 12),

                        _buildModuleTile(
                          icone: Icons.inventory_2_outlined,
                          titre: 'Catalogue & Produits',
                          description:
                              'Ajouter, modifier et supprimer les produits',
                          couleur: Colors.blue,
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ProductManagementScreen(),
                              ),
                            );

                            // Actualiser les statistiques au retour
                            // depuis la page de gestion des produits.
                            if (!mounted) return;

                            await _loadData();
                          },
                        ),

                        _buildModuleTile(
                          icone: Icons.receipt_long_outlined,
                          titre: 'Gestion des dépenses',
                          description: 'Enregistrer et consulter les dépenses',
                          couleur: Colors.red,
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ExpenseManagementScreen(),
                              ),
                            );

                            if (!mounted) return;
                            await _loadData();
                          },
                        ),

                        _buildModuleTile(
                          icone: Icons.swap_horiz_rounded,
                          titre: 'Mouvements de stock',
                          description: 'Gérer les entrées, sorties et consulter l’historique',
                          couleur: Colors.orange,
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const StockManagementScreen(),
                              ),
                            );

                            if (!mounted) return;
                            await _loadData();
                          },
                        ),

                        _buildModuleTile(
                          icone: Icons.point_of_sale_rounded,
                          titre: 'Encaisser une vente',
                          description: 'Enregistrer les ventes de la boutique',
                          couleur: Colors.green,
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SalesScreen(),
                              ),
                            );

                            if (!mounted) return;
                            await _loadData();
                          },
                        ),

                        _buildModuleTile(
                          icone: Icons.security_outlined,
                          titre: 'Journal d’audit & Sécurité',
                          description: 'Consulter les actions et alertes',
                          couleur: Colors.purple,
                          onTap: () => _notifyModule('Journal d’audit'),
                        ),
                        _buildModuleTile(
                          icone: Icons.history_rounded,
                          titre: 'Historique des ventes',
                          description: 'Consulter les ventes, les factures et gérer les annulations',
                          couleur: Colors.deepPurple,
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SalesHistoryScreen(),
                              ),
                            );

                            if (!mounted) return;

                            await _loadData();
                          },
                        ),
                        const SizedBox(height: 20),

                        Center(
                          child: Text(
                            'Boutique Pro • Administration',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  // =========================================================
  // BANNIERE DE BIENVENUE
  // =========================================================

  Widget _buildWelcomeBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.20),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 27,
            backgroundColor: Colors.white,
            child: Icon(
              Icons.admin_panel_settings,
              color: primaryColor,
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bonjour, $_adminNom',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Bienvenue dans votre espace de gestion.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.verified_user, color: Colors.white, size: 23),
        ],
      ),
    );
  }

  // =========================================================
  // MESSAGE D'ERREUR
  // =========================================================

  Widget _buildErrorMessage() {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(color: Colors.amber.shade900, fontSize: 13),
            ),
          ),
          IconButton(
            tooltip: 'Réessayer',
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // TITRES DES SECTIONS
  // =========================================================

  Widget _buildSectionTitle(String titre, IconData icone) {
    return Row(
      children: [
        Icon(icone, color: primaryColor, size: 22),
        const SizedBox(width: 9),
        Text(
          titre,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // GRILLE DES INDICATEURS
  // =========================================================

  Widget _buildKpiGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 600;

        final nombreAlertes = _getStat('etat_du_stock', [
          'articles_en_alerte',
        ], valeurParDefaut: _alerts.length.toString());

        return GridView.count(
          crossAxisCount: isWide ? 4 : 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: isWide ? 1.25 : 1.15,
          children: [
            _buildKpiCard(
              titre: "Chiffre d'affaires du mois",
              valeur:
                  '${_getStat('indicateurs_du_mois', ['chiffre_affaires'])} \$',
              icone: Icons.payments_outlined,
              couleur: Colors.green,
            ),
            _buildKpiCard(
              titre: 'Bénéfice net du mois',
              valeur: '${_getStat('indicateurs_du_mois', ['benefice_net'])} \$',
              icone: Icons.trending_up,
              couleur: Colors.teal,
            ),
            _buildKpiCard(
              titre: 'Ventes du mois',
              valeur: _getStat('indicateurs_du_mois', ['nombre_ventes']),
              icone: Icons.shopping_bag_outlined,
              couleur: Colors.indigo,
            ),
            _buildKpiCard(
              titre: 'Alertes de stock',
              valeur: nombreAlertes,
              icone: Icons.warning_amber_rounded,
              couleur: _alerts.isNotEmpty ? Colors.red : Colors.blueGrey,
            ),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String titre,
    required String valeur,
    required IconData icone,
    required Color couleur,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titre,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.grey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(icone, color: couleur, size: 21),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valeur,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: couleur,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // ALERTES DE STOCK
  // =========================================================

  Widget _buildStockAlerts() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Alertes de stock (${_alerts.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 1,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _alerts.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item = _toMap(_alerts[index]);

              final nom = item['nom'] ?? 'Produit inconnu';

              final qte = item['quantite_stock'] ?? 0;

              final seuil = item['seuil_alerte'] ?? 5;

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.red.shade50,
                  child: const Icon(Icons.priority_high, color: Colors.red),
                ),
                title: Text(
                  nom.toString(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('Stock : $qte unité(s) • Seuil : $seuil'),
                trailing: const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // =========================================================
  // MODULES DE GESTION
  // =========================================================

  Widget _buildModuleTile({
    required IconData icone,
    required String titre,
    required String description,
    required Color couleur,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: couleur.withValues(alpha: 0.12),
          child: Icon(icone, color: couleur),
        ),
        title: Text(
          titre,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(
          description,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 15,
          color: Colors.grey,
        ),
        onTap: onTap,
      ),
    );
  }

  // =========================================================
  // NOTIFICATION DES MODULES
  // =========================================================

  void _notifyModule(String nom) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Le module "$nom" sera connecté dans la prochaine étape.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
