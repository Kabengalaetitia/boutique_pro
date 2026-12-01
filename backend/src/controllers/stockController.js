
const pool = require('../config/db');

// =====================================================
// 1. CONSULTER L'HISTORIQUE DES MOUVEMENTS DE STOCK
// =====================================================

exports.getAllMovements = async (req, res) => {
  try {
    const {
      product_id,
      type_mouvement,
      limit
    } = req.query;

    let query = `
      SELECT
        ms.id,
        ms.type_mouvement,
        ms.motif,
        ms.quantite,
        ms.stock_avant,
        ms.stock_apres,
        ms.date_mouvement,

        p.id AS produit_id,
        p.nom AS produit_nom,
        p.code_reference AS produit_code_reference,

        u.nom AS administrateur_responsable,
        f.nom AS fournisseur_nom

      FROM Mouvements_stock ms

      INNER JOIN Produits p
        ON ms.produit_id = p.id

      LEFT JOIN Utilisateurs u
        ON ms.administrateur_id = u.id

      LEFT JOIN Fournisseurs f
        ON ms.fournisseur_id = f.id

      WHERE 1 = 1
    `;

    const params = [];

    // Filtrer par produit
    if (product_id) {
      const productId = Number(product_id);

      if (!Number.isInteger(productId) || productId <= 0) {
        return res.status(400).json({
          status: 'error',
          message: 'Identifiant de produit invalide.'
        });
      }

      query += ` AND ms.produit_id = ?`;
      params.push(productId);
    }

    // Filtrer par type de mouvement
    if (type_mouvement) {
      const type = type_mouvement.toUpperCase();

      if (!['ENTREE', 'SORTIE'].includes(type)) {
        return res.status(400).json({
          status: 'error',
          message: 'Le type de mouvement doit être ENTREE ou SORTIE.'
        });
      }

      query += ` AND ms.type_mouvement = ?`;
      params.push(type);
    }

    // Limiter le nombre de résultats
    const requestedLimit = Number.parseInt(limit, 10);
    const nombreLimite = Number.isInteger(requestedLimit)
      ? Math.min(Math.max(requestedLimit, 1), 500)
      : 100;

    query += ` ORDER BY ms.date_mouvement DESC LIMIT ?`;
    params.push(nombreLimite);

    const [movements] = await pool.query(query, params);

    return res.status(200).json({
      status: 'success',
      total: movements.length,
      data: movements
    });

  } catch (error) {
    console.error('Erreur historique stock :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération des mouvements de stock.'
    });
  }
};


// =====================================================
// 2. ENREGISTRER UNE ENTRÉE DE STOCK
// Réapprovisionnement ou réception fournisseur
// =====================================================

exports.createStockEntry = async (req, res) => {
  const connection = await pool.getConnection();
  let transactionStarted = false;

  try {
    const {
      produit_id,
      quantite,
      fournisseur_id,
      motif
    } = req.body;

    const productId = Number(produit_id);
    const qty = Number(quantite);

    // Vérifier les données obligatoires
    if (
      !Number.isInteger(productId) ||
      productId <= 0 ||
      !Number.isInteger(qty) ||
      qty <= 0
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'L’identifiant du produit et une quantité entière strictement positive sont obligatoires.'
      });
    }

    const supplierId = fournisseur_id
      ? Number(fournisseur_id)
      : null;

    if (
      supplierId !== null &&
      (!Number.isInteger(supplierId) || supplierId <= 0)
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant du fournisseur invalide.'
      });
    }

    await connection.beginTransaction();
    transactionStarted = true;

    // Verrouiller le produit pour éviter les modifications simultanées
    const [products] = await connection.query(
      `SELECT id, nom, stock_actuel
       FROM Produits
       WHERE id = ?
       FOR UPDATE`,
      [productId]
    );

    if (products.length === 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(404).json({
        status: 'error',
        message: 'Produit introuvable.'
      });
    }

    // Vérifier l'existence du fournisseur, si renseigné
    if (supplierId !== null) {
      const [suppliers] = await connection.query(
        'SELECT id FROM Fournisseurs WHERE id = ?',
        [supplierId]
      );

      if (suppliers.length === 0) {
        await connection.rollback();
        transactionStarted = false;

        return res.status(404).json({
          status: 'error',
          message: 'Fournisseur introuvable.'
        });
      }
    }

    const currentStock = Number(products[0].stock_actuel);
    const newStock = currentStock + qty;

    const motifMouvement = motif && motif.trim()
      ? motif.trim()
      : 'REAPPROVISIONNEMENT_FOURNISSEUR';

    // 1. Enregistrer le mouvement d'entrée
    const [movementRes] = await connection.query(`
      INSERT INTO Mouvements_stock (
        produit_id,
        type_mouvement,
        motif,
        quantite,
        stock_avant,
        stock_apres,
        administrateur_id,
        fournisseur_id
      )
      VALUES (?, 'ENTREE', ?, ?, ?, ?, ?, ?)
    `, [
      productId,
      motifMouvement,
      qty,
      currentStock,
      newStock,
      req.user.id,
      supplierId
    ]);

    // 2. Mettre à jour le stock du produit
    await connection.query(
      `UPDATE Produits
       SET stock_actuel = ?
       WHERE id = ?`,
      [newStock, productId]
    );

    // 3. Enregistrer l'action dans l'historique
    await connection.query(`
      INSERT INTO Historiques_actions (
        utilisateur_id,
        action,
        table_concernee,
        identifiant_enregistrement,
        anciennes_donnees,
        nouvelles_donnees,
        adresse_ip
      )
      VALUES (
        ?,
        'ENTREE_STOCK',
        'Produits',
        ?,
        JSON_OBJECT('stock_actuel', ?),
        JSON_OBJECT(
          'quantite_ajoutee', ?,
          'nouveau_stock', ?
        ),
        ?
      )
    `, [
      req.user.id,
      productId,
      currentStock,
      qty,
      newStock,
      req.ip || '127.0.0.1'
    ]);

    await connection.commit();
    transactionStarted = false;

    return res.status(201).json({
      status: 'success',
      message: `Entrée de ${qty} unité(s) validée pour "${products[0].nom}".`,
      stock_precedent: currentStock,
      quantite_ajoutee: qty,
      nouveau_stock: newStock,
      mouvement_id: movementRes.insertId
    });

  } catch (error) {
    if (transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur entrée stock :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de l’enregistrement de l’entrée de stock.'
    });

  } finally {
    connection.release();
  }
};


// =====================================================
// 3. ENREGISTRER UNE SORTIE DE STOCK
// Perte, casse, vol ou retrait administratif
// =====================================================

exports.createStockExit = async (req, res) => {
  const connection = await pool.getConnection();
  let transactionStarted = false;

  try {
    const {
      produit_id,
      quantite,
      motif
    } = req.body;

    const productId = Number(produit_id);
    const qty = Number(quantite);

    // Vérifier les données obligatoires
    if (
      !Number.isInteger(productId) ||
      productId <= 0 ||
      !Number.isInteger(qty) ||
      qty <= 0 ||
      !motif ||
      !motif.trim()
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Produit, quantité entière strictement positive et motif de sortie sont obligatoires.'
      });
    }

    await connection.beginTransaction();
    transactionStarted = true;

    // Verrouiller le produit
    const [products] = await connection.query(
      `SELECT id, nom, stock_actuel
       FROM Produits
       WHERE id = ?
       FOR UPDATE`,
      [productId]
    );

    if (products.length === 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(404).json({
        status: 'error',
        message: 'Produit introuvable.'
      });
    }

    const currentStock = Number(products[0].stock_actuel);

    // Interdire les stocks négatifs
    if (currentStock < qty) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(400).json({
        status: 'error',
        message: `Stock insuffisant. Stock actuel : ${currentStock}. Quantité demandée : ${qty}. Les stocks négatifs sont interdits.`
      });
    }

    const newStock = currentStock - qty;
    const motifMouvement = motif.trim();

    // 1. Enregistrer le mouvement de sortie
    const [movementRes] = await connection.query(`
      INSERT INTO Mouvements_stock (
        produit_id,
        type_mouvement,
        motif,
        quantite,
        stock_avant,
        stock_apres,
        administrateur_id
      )
      VALUES (?, 'SORTIE', ?, ?, ?, ?, ?)
    `, [
      productId,
      motifMouvement,
      qty,
      currentStock,
      newStock,
      req.user.id
    ]);

    // 2. Mettre à jour le stock du produit
    await connection.query(
      `UPDATE Produits
       SET stock_actuel = ?
       WHERE id = ?`,
      [newStock, productId]
    );

    // 3. Enregistrer l'action dans l'historique
    await connection.query(`
      INSERT INTO Historiques_actions (
        utilisateur_id,
        action,
        table_concernee,
        identifiant_enregistrement,
        anciennes_donnees,
        nouvelles_donnees,
        adresse_ip
      )
      VALUES (
        ?,
        'SORTIE_STOCK',
        'Produits',
        ?,
        JSON_OBJECT('stock_actuel', ?),
        JSON_OBJECT(
          'quantite_retiree', ?,
          'motif', ?,
          'nouveau_stock', ?
        ),
        ?
      )
    `, [
      req.user.id,
      productId,
      currentStock,
      qty,
      motifMouvement,
      newStock,
      req.ip || '127.0.0.1'
    ]);

    await connection.commit();
    transactionStarted = false;

    return res.status(201).json({
      status: 'success',
      message: `Sortie de ${qty} unité(s) enregistrée pour "${products[0].nom}". Motif : ${motifMouvement}.`,
      stock_precedent: currentStock,
      quantite_retiree: qty,
      nouveau_stock: newStock,
      mouvement_id: movementRes.insertId
    });

  } catch (error) {
    if (transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur sortie stock :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de l’enregistrement de la sortie de stock.'
    });

  } finally {
    connection.release();
  }
};


// =====================================================
// 4. OBTENIR LES ALERTES DE STOCK CRITIQUE
// =====================================================

exports.getStockAlerts = async (req, res) => {
  try {
    const [alerts] = await pool.query(`
      SELECT
        p.id,
        p.nom,
        p.code_reference,
        p.stock_actuel,
        p.seuil_alerte,

        c.nom AS categorie_nom,

        GREATEST(
          p.seuil_alerte - p.stock_actuel,
          0
        ) AS quantite_a_commander,

        CASE
          WHEN p.stock_actuel = 0
            THEN 'RUPTURE_TOTALE'
          ELSE 'STOCK_CRITIQUE'
        END AS niveau_urgence

      FROM Produits p

      INNER JOIN Categories c
        ON p.categorie_id = c.id

      WHERE p.stock_actuel <= p.seuil_alerte

      ORDER BY
        p.stock_actuel ASC,
        p.nom ASC
    `);

    return res.status(200).json({
      status: 'success',
      total_alertes: alerts.length,
      data: alerts
    });

  } catch (error) {
    console.error('Erreur alertes stock :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération des alertes de stock.'
    });
  }
};
