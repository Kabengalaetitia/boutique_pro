
const pool = require('../config/db');
const jwt = require('jsonwebtoken');
const cloudinary = require('cloudinary').v2;
const { Readable } = require('stream');

// =====================================================
// CONFIGURATION CLOUDINARY
// =====================================================

cloudinary.config({
  cloud_name: process.env.CLOUDINARY_CLOUD_NAME,
  api_key: process.env.CLOUDINARY_API_KEY,
  api_secret: process.env.CLOUDINARY_API_SECRET
});
// =====================================================
// FONCTION UTILITAIRE : DÉTECTER LE RÔLE DE L'UTILISATEUR
// =====================================================

function detectUserRole(req) {
  try {
    const authHeader = req.headers['authorization'];

    if (!authHeader) return 'guest';

    const token = authHeader.split(' ')[1];

    if (!token) return 'guest';

    const decoded = jwt.verify(token, process.env.JWT_SECRET);

    return decoded.role || 'guest';

  } catch (error) {
    return 'guest';
  }
}


// =====================================================
// 1. LISTER TOUS LES PRODUITS
// Recherche, catégorie, disponibilité et alertes de stock
// =====================================================

exports.getAllProducts = async (req, res) => {
  try {
    const role = detectUserRole(req);

    const {
      search,
      category_id,
      in_stock,
      alert_only
    } = req.query;

    let query = `
      SELECT
        p.id,
        p.nom,
        p.code_reference,
        p.description,
        p.categorie_id,
        c.nom AS categorie_nom,
        p.prix_vente,
        p.stock_actuel,
        p.seuil_alerte,
        p.adresse_image,
        p.date_creation
    `;

    // Les données d'achat et de rentabilité sont réservées aux administrateurs
    if (role === 'admin') {
      query += `,
        p.prix_achat,
        ROUND(
          (p.prix_vente - p.prix_achat),
          2
        ) AS marge_unitaire,
        ROUND(
          ((p.prix_vente - p.prix_achat) /
          NULLIF(p.prix_vente, 0)) * 100,
          1
        ) AS pourcentage_marge
      `;
    }

    query += `
      FROM Produits p
      INNER JOIN Categories c
        ON p.categorie_id = c.id
      WHERE 1 = 1
    `;

    const params = [];

    // Recherche par nom ou code de référence
    if (search && search.trim()) {
      query += `
        AND (
          p.nom LIKE ?
          OR p.code_reference LIKE ?
        )
      `;

      const recherche = `%${search.trim()}%`;

      params.push(recherche, recherche);
    }

    // Filtrer par catégorie
    if (category_id) {
      query += ` AND p.categorie_id = ?`;
      params.push(category_id);
    }

    // Afficher uniquement les produits disponibles
    if (in_stock === 'true') {
      query += ` AND p.stock_actuel > 0`;
    }

    // Afficher les produits sous le seuil d'alerte (administrateur)
    if (alert_only === 'true' && role === 'admin') {
      query += `
        AND p.stock_actuel <= p.seuil_alerte
      `;
    }

    query += ` ORDER BY p.id DESC`;

    const [products] = await pool.query(query, params);

    return res.status(200).json({
      status: 'success',
      vue_utilisateur: role === 'admin'
        ? 'ADMINISTRATEUR (avec marges)'
        : 'CLIENT (prix public uniquement)',
      total: products.length,
      data: products
    });

  } catch (error) {
    console.error('Erreur liste produits :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération des produits.'
    });
  }
};


// =====================================================
// 2. OBTENIR UN PRODUIT PAR SON IDENTIFIANT
// =====================================================

exports.getProductById = async (req, res) => {
  try {
    const role = detectUserRole(req);
    const productId = Number.parseInt(req.params.id, 10);

    if (!Number.isInteger(productId) || productId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de produit invalide.'
      });
    }

    let query = `
      SELECT
        p.id,
        p.nom,
        p.code_reference,
        p.description,
        p.categorie_id,
        c.nom AS categorie_nom,
        p.prix_vente,
        p.stock_actuel,
        p.seuil_alerte,
        p.adresse_image,
        p.date_creation
    `;

    if (role === 'admin') {
      query += `,
        p.prix_achat,
        ROUND(
          p.prix_vente - p.prix_achat,
          2
        ) AS marge_unitaire
      `;
    }

    query += `
      FROM Produits p
      INNER JOIN Categories c
        ON p.categorie_id = c.id
      WHERE p.id = ?
    `;

    const [rows] = await pool.query(query, [productId]);

    if (rows.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Produit introuvable.'
      });
    }

    return res.status(200).json({
      status: 'success',
      data: rows[0]
    });

  } catch (error) {
    console.error('Erreur détail produit :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération du produit.'
    });
  }
};


// =====================================================
// 3. CRÉER UN NOUVEAU PRODUIT
// Administrateur uniquement
// =====================================================

exports.createProduct = async (req, res) => {
  const connection = await pool.getConnection();
  let transactionStarted = false;

  try {
    const {
      nom,
      code_reference,
      description,
      categorie_id,
      prix_achat,
      prix_vente,
      stock_actuel,
      seuil_alerte,
      adresse_image
    } = req.body;

    // Vérification des champs obligatoires
    if (
      !nom ||
      !code_reference ||
      !categorie_id ||
      prix_achat === undefined ||
      prix_vente === undefined
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Nom, code_reference, categorie_id, prix_achat et prix_vente sont obligatoires.'
      });
    }

    const nomProduit = nom.trim();
    const codeReference = code_reference.trim().toUpperCase();

    const categorieId = Number(categorie_id);
    const prixAchat = Number(prix_achat);
    const prixVente = Number(prix_vente);
    const stockInitial = stock_actuel === undefined
      ? 0
      : Number(stock_actuel);
    const seuilAlerte = seuil_alerte === undefined
      ? 5
      : Number(seuil_alerte);

    // Vérification des valeurs numériques
    if (
      !Number.isInteger(categorieId) ||
      categorieId <= 0 ||
      !Number.isFinite(prixAchat) ||
      !Number.isFinite(prixVente) ||
      !Number.isInteger(stockInitial) ||
      !Number.isInteger(seuilAlerte) ||
      prixAchat < 0 ||
      prixVente < 0 ||
      stockInitial < 0 ||
      seuilAlerte < 0
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Les prix, le stock, le seuil et la catégorie doivent contenir des valeurs valides et positives.'
      });
    }

    // Vérifier la cohérence commerciale
    if (prixVente < prixAchat) {
      return res.status(400).json({
        status: 'error',
        message: 'Le prix de vente ne peut pas être inférieur au prix d’achat.'
      });
    }

    await connection.beginTransaction();
    transactionStarted = true;

    // Vérifier l'existence de la catégorie
    const [categories] = await connection.query(
      'SELECT id FROM Categories WHERE id = ?',
      [categorieId]
    );

    if (categories.length === 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(404).json({
        status: 'error',
        message: 'La catégorie sélectionnée est introuvable.'
      });
    }

    // Vérifier l'unicité du code de référence
    const [existing] = await connection.query(
      'SELECT id FROM Produits WHERE code_reference = ?',
      [codeReference]
    );

    if (existing.length > 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(409).json({
        status: 'error',
        message: 'Ce code de référence est déjà utilisé.'
      });
    }

    // Insérer le produit
    const [result] = await connection.query(`
      INSERT INTO Produits (
        nom,
        code_reference,
        description,
        categorie_id,
        prix_achat,
        prix_vente,
        stock_actuel,
        seuil_alerte,
        adresse_image
      )
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `, [
      nomProduit,
      codeReference,
      description ? description.trim() : null,
      categorieId,
      prixAchat,
      prixVente,
      stockInitial,
      seuilAlerte,
      adresse_image || null
    ]);

    // Enregistrer le stock initial dans l'historique
    // Le stock est déjà renseigné dans Produits :
    // ce mouvement sert uniquement à tracer l'entrée initiale.
    if (stockInitial > 0) {
      await connection.query(`
        INSERT INTO Mouvements_stock (
          produit_id,
          type_mouvement,
          motif,
          quantite,
          stock_avant,
          stock_apres,
          administrateur_id
        )
        VALUES (?, 'ENTREE', 'STOCK_INITIAL', ?, 0, ?, ?)
      `, [
        result.insertId,
        stockInitial,
        stockInitial,
        req.user.id
      ]);
    }

    await connection.commit();
    transactionStarted = false;

    return res.status(201).json({
      status: 'success',
      message: 'Produit ajouté au catalogue avec succès.',
      data: {
        id: result.insertId,
        nom: nomProduit,
        code_reference: codeReference,
        stock_actuel: stockInitial
      }
    });

  } catch (error) {
    if (transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur création produit :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la création du produit.'
    });

  } finally {
    connection.release();
  }
};


// =====================================================
// 4. MODIFIER UN PRODUIT
// Administrateur uniquement
// Le stock ne peut pas être modifié ici
// =====================================================

exports.updateProduct = async (req, res) => {
  try {
    const productId = Number.parseInt(req.params.id, 10);

    const {
      nom,
      code_reference,
      description,
      categorie_id,
      prix_achat,
      prix_vente,
      seuil_alerte,
      adresse_image
    } = req.body;

    if (!Number.isInteger(productId) || productId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de produit invalide.'
      });
    }

    if (
      !nom ||
      !code_reference ||
      !categorie_id ||
      prix_achat === undefined ||
      prix_vente === undefined ||
      seuil_alerte === undefined
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Veuillez renseigner tous les champs obligatoires du produit.'
      });
    }

    const nomProduit = nom.trim();
    const codeReference = code_reference.trim().toUpperCase();
    const categorieId = Number(categorie_id);
    const prixAchat = Number(prix_achat);
    const prixVente = Number(prix_vente);
    const seuilAlerte = Number(seuil_alerte);

    if (
      !Number.isInteger(categorieId) ||
      categorieId <= 0 ||
      !Number.isFinite(prixAchat) ||
      !Number.isFinite(prixVente) ||
      !Number.isInteger(seuilAlerte) ||
      prixAchat < 0 ||
      prixVente < 0 ||
      seuilAlerte < 0
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Veuillez fournir des valeurs numériques valides et positives.'
      });
    }

    if (prixVente < prixAchat) {
      return res.status(400).json({
        status: 'error',
        message: 'Le prix de vente ne peut pas être inférieur au prix d’achat.'
      });
    }

    // Vérifier que le produit existe
    const [products] = await pool.query(
      'SELECT id FROM Produits WHERE id = ?',
      [productId]
    );

    if (products.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Produit introuvable.'
      });
    }

    // Vérifier que la catégorie existe
    const [categories] = await pool.query(
      'SELECT id FROM Categories WHERE id = ?',
      [categorieId]
    );

    if (categories.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'La catégorie sélectionnée est introuvable.'
      });
    }

    // Vérifier que le code n'appartient pas à un autre produit
    const [existing] = await pool.query(
      `SELECT id
       FROM Produits
       WHERE code_reference = ? AND id != ?`,
      [codeReference, productId]
    );

    if (existing.length > 0) {
      return res.status(409).json({
        status: 'error',
        message: 'Ce code de référence est déjà utilisé par un autre produit.'
      });
    }

    // Mise à jour des informations du produit
    // stock_actuel est volontairement exclu.
    const [result] = await pool.query(`
      UPDATE Produits
      SET
        nom = ?,
        code_reference = ?,
        description = ?,
        categorie_id = ?,
        prix_achat = ?,
        prix_vente = ?,
        seuil_alerte = ?,
        adresse_image = ?
      WHERE id = ?
    `, [
      nomProduit,
      codeReference,
      description ? description.trim() : null,
      categorieId,
      prixAchat,
      prixVente,
      seuilAlerte,
      adresse_image || null,
      productId
    ]);

    return res.status(200).json({
      status: 'success',
      message: 'Fiche produit mise à jour avec succès.'
    });

  } catch (error) {
    console.error('Erreur modification produit :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la modification du produit.'
    });
  }
};


// =====================================================
// 5. SUPPRIMER UN PRODUIT
// Protection de l'historique des ventes et du stock
// =====================================================

exports.deleteProduct = async (req, res) => {
  try {
    const productId = Number.parseInt(req.params.id, 10);

    if (!Number.isInteger(productId) || productId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de produit invalide.'
      });
    }

    // Vérifier que le produit existe
    const [products] = await pool.query(
      'SELECT id FROM Produits WHERE id = ?',
      [productId]
    );

    if (products.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Produit introuvable.'
      });
    }

    // Vérifier l'historique des ventes
    const [sales] = await pool.query(
      `SELECT id
       FROM Lignes_vente
       WHERE produit_id = ?
       LIMIT 1`,
      [productId]
    );

    if (sales.length > 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Suppression impossible : ce produit apparaît dans l’historique des ventes. Il doit être conservé pour préserver les bilans comptables.'
      });
    }

    // Vérifier l'historique des mouvements de stock
    const [movements] = await pool.query(
      `SELECT id
       FROM Mouvements_stock
       WHERE produit_id = ?
       LIMIT 1`,
      [productId]
    );

    if (movements.length > 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Suppression impossible : ce produit possède un historique de mouvements de stock. Il doit être conservé pour assurer la traçabilité.'
      });
    }

    // Supprimer le produit
    const [result] = await pool.query(
      'DELETE FROM Produits WHERE id = ?',
      [productId]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Produit introuvable.'
      });
    }

    return res.status(200).json({
      status: 'success',
      message: 'Produit supprimé du catalogue avec succès.'
    });

  } catch (error) {
    console.error('Erreur suppression produit :', error);

    if (error.code === 'ER_ROW_IS_REFERENCED_2') {
      return res.status(400).json({
        status: 'error',
        message: 'Suppression impossible : ce produit est encore référencé dans une autre table.'
      });
    }

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la suppression du produit.'
    });
  }
};
// =====================================================
// 6. ENVOYER UNE IMAGE DE PRODUIT
// =====================================================

// =====================================================
// ENVOYER UNE IMAGE VERS CLOUDINARY
// =====================================================

exports.uploadProductImage = async (req, res) => {
  try {
    if (!req.file || !req.file.buffer) {
      return res.status(400).json({
        status: 'error',
        message: 'Veuillez sélectionner une image.'
      });
    }

    // Vérifier la configuration Cloudinary
    if (
      !process.env.CLOUDINARY_CLOUD_NAME ||
      !process.env.CLOUDINARY_API_KEY ||
      !process.env.CLOUDINARY_API_SECRET
    ) {
      console.error('Configuration Cloudinary incomplète.');

      return res.status(500).json({
        status: 'error',
        message: 'Le service de stockage des images est indisponible.'
      });
    }

    // Envoyer le fichier en mémoire vers Cloudinary
    const result = await new Promise((resolve, reject) => {
      const uploadStream = cloudinary.uploader.upload_stream(
        {
          folder: 'boutique_pro/products',
          resource_type: 'image'
        },
        (error, uploadedImage) => {
          if (error) {
            return reject(error);
          }

          resolve(uploadedImage);
        }
      );

      Readable.from([req.file.buffer]).pipe(uploadStream);
    });

    console.log('Image envoyée vers Cloudinary :', result.public_id);

    return res.status(201).json({
      status: 'success',
      message: 'Image envoyée avec succès.',
      image: result.secure_url
    });

  } catch (error) {
    console.error('Erreur upload Cloudinary :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de l’envoi de l’image vers le stockage.'
    });
  }
};