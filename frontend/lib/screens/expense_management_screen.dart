import 'package:material_ui/material_ui.dart';

import '../services/expense_service.dart';

class ExpenseManagementScreen extends StatefulWidget {
  const ExpenseManagementScreen({super.key});

  @override
  State<ExpenseManagementScreen> createState() =>
      _ExpenseManagementScreenState();
}

class _ExpenseManagementScreenState extends State<ExpenseManagementScreen> {
  static const Color primaryColor = Color(0xFF1E3A8A);
  static const Color backgroundColor = Color(0xFFF1F5F9);

  bool _loading = true;
  bool _saving = false;

  List<Map<String, dynamic>> _expenses = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadExpenses();
  }

  // =====================================================
  // CHARGEMENT DES DEPENSES
  // =====================================================

  Future<void> _loadExpenses() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final expenses = await ExpenseService.fetchExpenses();

      if (!mounted) return;

      setState(() {
        _expenses = expenses;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage = e.toString();
      });
    }
  }

  // =====================================================
  // CONVERSION ET FORMATAGE
  // =====================================================

  double _toAmount(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatAmount(dynamic value) {
    final amount = _toAmount(value);
    return amount.toStringAsFixed(2);
  }

  String _formatDate(dynamic value) {
    if (value == null) return 'Date inconnue';

    final date = DateTime.tryParse(value.toString());

    if (date == null) return value.toString();

    final localDate = date.toLocal();

    final day = localDate.day.toString().padLeft(2, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    final year = localDate.year.toString();

    final hour = localDate.hour.toString().padLeft(2, '0');
    final minute = localDate.minute.toString().padLeft(2, '0');

    return '$day/$month/$year à $hour:$minute';
  }

  double get _totalExpenses {
    return _expenses.fold<double>(
      0,
      (total, expense) => total + _toAmount(expense['montant']),
    );
  }

  // =====================================================
  // MESSAGE
  // =====================================================

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =====================================================
  // FORMULAIRE D'ENREGISTREMENT
  // =====================================================

  Future<void> _openExpenseForm() async {
    final formKey = GlobalKey<FormState>();

    final motifController = TextEditingController();
    final montantController = TextEditingController();
    final categorieController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: !_saving,
      builder: (dialogContext) {
        final navigator = Navigator.of(dialogContext);

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Nouvelle dépense',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 450,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: motifController,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Motif de la dépense',
                            hintText: 'Ex. : Achat de fournitures',
                            prefixIcon: Icon(Icons.description_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Le motif est obligatoire';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 14),

                        TextFormField(
                          controller: montantController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Montant',
                            hintText: 'Ex. : 25000',
                            prefixIcon: Icon(Icons.payments_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final amount = double.tryParse(
                              (value ?? '').trim().replaceAll(',', '.'),
                            );

                            if (value == null || value.trim().isEmpty) {
                              return 'Le montant est obligatoire';
                            }

                            if (amount == null || amount <= 0) {
                              return 'Entrez un montant supérieur à zéro';
                            }

                            return null;
                          },
                        ),

                        const SizedBox(height: 14),

                        TextFormField(
                          controller: categorieController,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Catégorie',
                            hintText: 'Ex. : Transport, Loyer, Électricité',
                            prefixIcon: Icon(Icons.category_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'La catégorie est obligatoire';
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
                      : () => Navigator.pop(dialogContext, false),
                  child: const Text('Annuler'),
                ),
                FilledButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          final montant = double.parse(
                            montantController.text.trim().replaceAll(',', '.'),
                          );

                          setState(() => _saving = true);
                          setDialogState(() {});

                          try {
                            final result = await ExpenseService.createExpense(
                              motif: motifController.text.trim(),
                              montant: montant,
                              categorie: categorieController.text.trim(),
                            );

                            if (!mounted || !navigator.mounted) return;

                            setState(() => _saving = false);

                            if (result['status'] == 'success') {
                              navigator.pop(true);
                            } else {
                              _showMessage(
                                result['message']?.toString() ??
                                    'Enregistrement impossible.',
                                error: true,
                              );
                              setDialogState(() {});
                            }
                          } catch (e) {
                            if (!mounted) return;

                            setState(() => _saving = false);

                            _showMessage(e.toString(), error: true);

                            setDialogState(() {});
                          }
                        },
                  icon: const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Enregistrement...' : 'Enregistrer'),
                ),
              ],
            );
          },
        );
      },
    );

    motifController.dispose();
    montantController.dispose();
    categorieController.dispose();

    if (saved == true && mounted) {
      _showMessage('Dépense enregistrée avec succès.');
      await _loadExpenses();
    }
  }

  // =====================================================
  // CARTE RECAPITULATIVE
  // =====================================================

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primaryColor, Color(0xFF2563EB)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 25,
            backgroundColor: Colors.white,
            child: Icon(
              Icons.account_balance_wallet_outlined,
              color: primaryColor,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Total des dépenses enregistrées',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 5),
                Text(
                  _formatAmount(_totalExpenses),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 23,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_expenses.length} dépense(s)',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // CARTE D'UNE DEPENSE
  // =====================================================

  Widget _buildExpenseCard(Map<String, dynamic> expense) {
    final motif = expense['motif']?.toString() ?? 'Sans motif';
    final categorie = expense['categorie']?.toString() ?? 'Non catégorisée';
    final adminNom =
        expense['admin_nom']?.toString() ?? 'Administrateur inconnu';

    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
                    Icons.receipt_long_outlined,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        motif,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        categorie,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatAmount(expense['montant']),
                  style: const TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),

            const Divider(height: 24),

            Row(
              children: [
                const Icon(Icons.person_outline, size: 16, color: Colors.grey),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    adminNom,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 15,
                  color: Colors.grey,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _formatDate(expense['date_depense']),
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // LISTE VIDE
  // =====================================================

  Widget _buildEmptyState() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 45),
      child: Column(
        children: [
          Icon(Icons.receipt_long_outlined, size: 60, color: Colors.grey),
          SizedBox(height: 12),
          Text(
            'Aucune dépense enregistrée.',
            style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w500),
          ),
          SizedBox(height: 5),
          Text(
            'Utilisez le bouton ci-dessous pour ajouter une dépense.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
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
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Gestion des dépenses',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _loading ? null : _loadExpenses,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _openExpenseForm,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle dépense'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: primaryColor))
          : RefreshIndicator(
              onRefresh: _loadExpenses,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildSummaryCard(),

                  const SizedBox(height: 24),

                  Row(
                    children: [
                      const Icon(Icons.history, color: primaryColor, size: 22),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'Historique des dépenses',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Text(
                        '${_expenses.length} élément(s)',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  if (_errorMessage != null)
                    Card(
                      color: Colors.amber.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            Text(
                              _errorMessage!,
                              style: TextStyle(color: Colors.amber.shade900),
                            ),
                            TextButton.icon(
                              onPressed: _loadExpenses,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Réessayer'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_expenses.isEmpty)
                    _buildEmptyState()
                  else
                    ..._expenses.map(_buildExpenseCard),

                  const SizedBox(height: 90),
                ],
              ),
            ),
    );
  }
}
