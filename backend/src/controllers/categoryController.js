
const pool = require('../config/db');

// =====================================================
// 1. LISTER TOUTES LES CATÉGORIES
// Avec le nombre de produits associés
// =====================================================

exports.getAllCategories = async (req, res) => {
  try {
    const [categories] = await pool.query(`
      SELECT
        c.id,
        c.nom,
        c.description,
        c.date_creation,
        COUNT(p.id) AS total_produits
      FROM Categories c
      LEFT JOIN Produits p ON c.id = p.categorie_id
      GROUP BY
        c.id,
        c.nom,
        c.description,
        c.date_creation
      ORDER BY c.nom ASC
    `);

    return res.status(200).json({
      status: 'success',
      count: categories.length,
      data: categories
    });

  } catch (error) {
    console.error('Erreur liste catégories :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération des catégories.'
    });
  }
};


// =====================================================
// 2. OBTENIR UNE CATÉGORIE PAR SON IDENTIFIANT
// =====================================================

exports.getCategoryById = async (req, res) => {
  try {
    const categoryId = Number.parseInt(req.params.id, 10);

    if (!Number.isInteger(categoryId) || categoryId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de catégorie invalide.'
      });
    }

    const [rows] = await pool.query(
      'SELECT * FROM Categories WHERE id = ?',
      [categoryId]
    );

    if (rows.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Catégorie introuvable.'
      });
    }

    return res.status(200).json({
      status: 'success',
      data: rows[0]
    });

  } catch (error) {
    console.error('Erreur récupération catégorie :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération de la catégorie.'
    });
  }
};


// =====================================================
// 3. CRÉER UNE NOUVELLE CATÉGORIE
// Administrateur uniquement
// =====================================================

exports.createCategory = async (req, res) => {
  try {
    const { nom, description } = req.body;

    if (!nom || !nom.trim()) {
      return res.status(400).json({
        status: 'error',
        message: 'Le nom de la catégorie est obligatoire.'
      });
    }

    const nomCategorie = nom.trim();
    const descriptionCategorie = description
      ? description.trim()
      : null;

    // Vérifier si la catégorie existe déjà
    const [existing] = await pool.query(
      'SELECT id FROM Categories WHERE nom = ?',
      [nomCategorie]
    );

    if (existing.length > 0) {
      return res.status(409).json({
        status: 'error',
        message: 'Une catégorie portant ce nom existe déjà.'
      });
    }

    // Insérer la nouvelle catégorie
    const [result] = await pool.query(
      `INSERT INTO Categories (nom, description)
       VALUES (?, ?)`,
      [nomCategorie, descriptionCategorie]
    );

    return res.status(201).json({
      status: 'success',
      message: 'Catégorie créée avec succès.',
      data: {
        id: result.insertId,
        nom: nomCategorie,
        description: descriptionCategorie
      }
    });

  } catch (error) {
    console.error('Erreur création catégorie :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la création de la catégorie.'
    });
  }
};


// =====================================================
// 4. MODIFIER UNE CATÉGORIE
// Administrateur uniquement
// =====================================================

exports.updateCategory = async (req, res) => {
  try {
    const categoryId = Number.parseInt(req.params.id, 10);
    const { nom, description } = req.body;

    if (!Number.isInteger(categoryId) || categoryId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de catégorie invalide.'
      });
    }

    if (!nom || !nom.trim()) {
      return res.status(400).json({
        status: 'error',
        message: 'Le nom de la catégorie est obligatoire.'
      });
    }

    const nomCategorie = nom.trim();
    const descriptionCategorie = description
      ? description.trim()
      : null;

    // Vérifier que le nom n'est pas utilisé par une autre catégorie
    const [existing] = await pool.query(
      `SELECT id
       FROM Categories
       WHERE nom = ? AND id != ?`,
      [nomCategorie, categoryId]
    );

    if (existing.length > 0) {
      return res.status(409).json({
        status: 'error',
        message: 'Une autre catégorie utilise déjà ce nom.'
      });
    }

    // Mise à jour de la catégorie
    const [result] = await pool.query(
      `UPDATE Categories
       SET nom = ?, description = ?
       WHERE id = ?`,
      [nomCategorie, descriptionCategorie, categoryId]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Catégorie introuvable.'
      });
    }

    return res.status(200).json({
      status: 'success',
      message: 'Catégorie mise à jour avec succès.'
    });

  } catch (error) {
    console.error('Erreur modification catégorie :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la modification de la catégorie.'
    });
  }
};


// =====================================================
// 5. SUPPRIMER UNE CATÉGORIE
// Vérifier qu'aucun produit ne lui est associé
// =====================================================

exports.deleteCategory = async (req, res) => {
  try {
    const categoryId = Number.parseInt(req.params.id, 10);

    if (!Number.isInteger(categoryId) || categoryId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de catégorie invalide.'
      });
    }

    // Vérifier que la catégorie existe
    const [categories] = await pool.query(
      'SELECT id FROM Categories WHERE id = ?',
      [categoryId]
    );

    if (categories.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Catégorie introuvable.'
      });
    }

    // Vérifier si des produits utilisent cette catégorie
    const [products] = await pool.query(
      'SELECT id FROM Produits WHERE categorie_id = ?',
      [categoryId]
    );

    if (products.length > 0) {
      return res.status(400).json({
        status: 'error',
        message: `Suppression impossible : ${products.length} produit(s) sont encore associés à cette catégorie. Veuillez les réaffecter à une autre catégorie avant de supprimer celle-ci.`
      });
    }

    // Supprimer la catégorie
    await pool.query(
      'DELETE FROM Categories WHERE id = ?',
      [categoryId]
    );

    return res.status(200).json({
      status: 'success',
      message: 'Catégorie supprimée avec succès.'
    });

  } catch (error) {
    console.error('Erreur suppression catégorie :', error);

    // Protection supplémentaire en cas de contrainte de clé étrangère
    if (error.code === 'ER_ROW_IS_REFERENCED_2') {
      return res.status(400).json({
        status: 'error',
        message: 'Suppression impossible : cette catégorie est encore utilisée par des produits.'
      });
    }

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la suppression de la catégorie.'
    });
  }
};
