
const pool = require('../config/db');

// =====================================================
// 1. CONSULTER TOUTES LES DÉPENSES
// =====================================================

exports.getAllExpenses = async (req, res) => {
  try {
    const [expenses] = await pool.query(`
      SELECT
        d.id,
        d.motif,
        d.montant,
        d.categorie,
        d.administrateur_id,
        d.date_depense,
        u.nom AS admin_nom,
        u.email AS admin_email
      FROM Depenses d
      LEFT JOIN Utilisateurs u
        ON d.administrateur_id = u.id
      ORDER BY d.date_depense DESC
    `);

    res.status(200).json({
      status: 'success',
      total: expenses.length,
      data: expenses
    });

  } catch (error) {
    console.error('Erreur récupération des dépenses :', error);

    res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération des dépenses.'
    });
  }
};


// =====================================================
// 2. ENREGISTRER UNE NOUVELLE DÉPENSE
// =====================================================

exports.createExpense = async (req, res) => {
  try {
    const { motif, montant, categorie } = req.body;

    // Vérification des champs obligatoires
    if (
      !motif ||
      montant === undefined ||
      montant === null ||
      !categorie
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Le motif, le montant et la catégorie sont obligatoires.'
      });
    }

    // Vérification du montant
    const montantNumerique = Number(montant);

    if (!Number.isFinite(montantNumerique) || montantNumerique <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Le montant doit être un nombre supérieur à zéro.'
      });
    }

    // Vérification du motif et de la catégorie
    if (
      typeof motif !== 'string' ||
      typeof categorie !== 'string' ||
      !motif.trim() ||
      !categorie.trim()
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Le motif et la catégorie doivent être valides.'
      });
    }

    // Vérification de la session administrateur
    if (!req.user || !req.user.id) {
      return res.status(401).json({
        status: 'error',
        message: 'Authentification requise.'
      });
    }

    // Insertion dans la base de données
    const [result] = await pool.query(`
      INSERT INTO Depenses (
        motif,
        montant,
        categorie,
        administrateur_id
      )
      VALUES (?, ?, ?, ?)
    `, [
      motif.trim(),
      montantNumerique,
      categorie.trim(),
      req.user.id
    ]);

    // Enregistrement dans l'historique des actions
    await pool.query(`
      INSERT INTO Historiques_actions (
        utilisateur_id,
        action,
        table_concernee,
        identifiant_enregistrement,
        nouvelles_donnees,
        adresse_ip
      )
      VALUES (?, ?, ?, ?, ?, ?)
    `, [
      req.user.id,
      'CREATION_DEPENSE',
      'Depenses',
      result.insertId,
      JSON.stringify({
        motif: motif.trim(),
        montant: montantNumerique,
        categorie: categorie.trim()
      }),
      req.ip
    ]);

    res.status(201).json({
      status: 'success',
      message: 'Dépense enregistrée avec succès.',
      id: result.insertId
    });

  } catch (error) {
    console.error('Erreur création dépense :', error);

    res.status(500).json({
      status: 'error',
      message: 'Erreur lors de l’enregistrement de la dépense.'
    });
  }
};
