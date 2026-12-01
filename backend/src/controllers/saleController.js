
const pool = require('../config/db');

// =====================================================
// 1. ENREGISTRER UNE VENTE
// =====================================================
exports.createSale = async (req, res) => {
  let connection;
  let transactionStarted = false;

  try {
    connection = await pool.getConnection();

    const {
      client_id,
      mode_paiement,
      reference_transaction,
      articles
    } = req.body;

    // Vérifier le panier
    if (!Array.isArray(articles) || articles.length === 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Le panier doit contenir au moins un article.'
      });
    }

    // Vérifier le mode de paiement
    const modesValides = ['ESPECES', 'MOBILE_MONEY', 'CARTE', 'AUTRE'];
    const modePaiement = String(mode_paiement || '').toUpperCase();

    if (!modesValides.includes(modePaiement)) {
      return res.status(400).json({
        status: 'error',
        message: `Mode de paiement invalide. Choisissez parmi : ${modesValides.join(', ')}.`
      });
    }

    // Vérifier le rôle de l'utilisateur connecté
    if (!req.user || !['admin', 'client'].includes(req.user.role)) {
      return res.status(403).json({
        status: 'error',
        message: 'Utilisateur non autorisé à effectuer cette opération.'
      });
    }

    // Regrouper les articles ayant le même produit
    // afin d'éviter les doublons dans une même vente.
    const panier = new Map();

    for (const item of articles) {
      const produitId = Number(item.produit_id);
      const quantite = Number(item.quantite);

      if (
        !Number.isInteger(produitId) ||
        produitId <= 0 ||
        !Number.isInteger(quantite) ||
        quantite <= 0
      ) {
        return res.status(400).json({
          status: 'error',
          message: 'Chaque article doit avoir un identifiant valide et une quantité entière positive.'
        });
      }

      panier.set(
        produitId,
        (panier.get(produitId) || 0) + quantite
      );
    }

    await connection.beginTransaction();
    transactionStarted = true;

    // Déterminer l'administrateur responsable de la vente
    let administrateurId;

    if (req.user.role === 'admin') {
      administrateurId = req.user.id;
    } else {
      // Pour une commande effectuée par un client,
      // rechercher un administrateur actif.
      const [administrateurs] = await connection.query(`
        SELECT id
        FROM Utilisateurs
        WHERE role = 'admin' AND est_actif = 1
        ORDER BY id ASC
        LIMIT 1
      `);

      if (administrateurs.length === 0) {
        await connection.rollback();
        transactionStarted = false;

        return res.status(400).json({
          status: 'error',
          message: 'Aucun administrateur actif ne peut enregistrer cette vente.'
        });
      }

      administrateurId = administrateurs[0].id;
    }

    // Déterminer le client associé à la vente
    const clientIdFinal =
      req.user.role === 'client' ? req.user.id : (client_id || null);

    // Vérifier que le client existe et possède le rôle client
    if (clientIdFinal !== null) {
      const [clients] = await connection.query(`
        SELECT id
        FROM Utilisateurs
        WHERE id = ?
          AND role = 'client'
          AND est_actif = 1
      `, [clientIdFinal]);

      if (clients.length === 0) {
        await connection.rollback();
        transactionStarted = false;

        return res.status(400).json({
          status: 'error',
          message: 'Le client sélectionné est introuvable ou inactif.'
        });
      }
    }

    // Vérifier les produits et calculer les montants
    const lignesArticlesTraitees = [];
    let montantTotalVente = 0;
    let coutTotalAchat = 0;

    for (const [produitId, quantiteDemandee] of panier) {
      const [produits] = await connection.query(`
        SELECT
          id,
          nom,
          prix_vente,
          prix_achat,
          stock_actuel
        FROM Produits
        WHERE id = ?
        FOR UPDATE
      `, [produitId]);

      if (produits.length === 0) {
        await connection.rollback();
        transactionStarted = false;

        return res.status(404).json({
          status: 'error',
          message: `Produit introuvable (ID : ${produitId}).`
        });
      }

      const produit = produits[0];

      if (Number(produit.stock_actuel) < quantiteDemandee) {
        await connection.rollback();
        transactionStarted = false;

        return res.status(400).json({
          status: 'error',
          message: `Stock insuffisant pour "${produit.nom}". Disponible : ${produit.stock_actuel}, demandé : ${quantiteDemandee}.`
        });
      }

      const prixVente = Number(produit.prix_vente);
      const prixAchat = Number(produit.prix_achat);

      montantTotalVente += prixVente * quantiteDemandee;
      coutTotalAchat += prixAchat * quantiteDemandee;

      lignesArticlesTraitees.push({
        produit_id: produit.id,
        nom: produit.nom,
        quantite: quantiteDemandee,
        prix_unitaire_vente: prixVente,
        cout_unitaire_achat: prixAchat
      });
    }

    // Générer un numéro de facture
    const numeroFacture =
      `FAC-${new Date().getFullYear()}-${Date.now()}`;

    // Insérer la vente principale
    const [venteResultat] = await connection.query(`
      INSERT INTO Ventes (
        numero_facture,
        client_id,
        administrateur_id,
        montant_total,
        mode_paiement,
        statut
      )
      VALUES (?, ?, ?, ?, ?, 'COMPLETEE')
    `, [
      numeroFacture,
      clientIdFinal,
      administrateurId,
      montantTotalVente.toFixed(2),
      modePaiement
    ]);

    const venteId = venteResultat.insertId;

    // Insérer les lignes de vente
    // IMPORTANT :
    // Les triggers diminuent automatiquement le stock
    // et enregistrent les mouvements de sortie.
    for (const ligne of lignesArticlesTraitees) {
      await connection.query(`
        INSERT INTO Lignes_vente (
          vente_id,
          produit_id,
          quantite,
          prix_unitaire_vente,
          cout_unitaire_achat
        )
        VALUES (?, ?, ?, ?, ?)
      `, [
        venteId,
        ligne.produit_id,
        ligne.quantite,
        ligne.prix_unitaire_vente,
        ligne.cout_unitaire_achat
      ]);
    }

    // Enregistrer le paiement
    await connection.query(`
      INSERT INTO Paiements (
        vente_id,
        montant,
        moyen_paiement,
        reference_transaction
      )
      VALUES (?, ?, ?, ?)
    `, [
      venteId,
      montantTotalVente.toFixed(2),
      modePaiement,
      reference_transaction || `PAY_${numeroFacture}`
    ]);

    // Calculer le bénéfice brut
    const beneficeBrut = montantTotalVente - coutTotalAchat;

    const margePourcentage =
      montantTotalVente > 0
        ? (beneficeBrut / montantTotalVente) * 100
        : 0;

    // Enregistrer l'action dans l'historique
    await connection.query(`
      INSERT INTO Historiques_actions (
        utilisateur_id,
        action,
        table_concernee,
        identifiant_enregistrement,
        nouvelles_donnees,
        adresse_ip
      )
      VALUES (
        ?, 'VENTE_ENREGISTREE', 'Ventes', ?,
        JSON_OBJECT('facture', ?, 'total', ?, 'benefice', ?),
        ?
      )
    `, [
      req.user.id,
      venteId,
      numeroFacture,
      montantTotalVente.toFixed(2),
      beneficeBrut.toFixed(2),
      req.ip || '127.0.0.1'
    ]);

    // Valider la transaction
    await connection.commit();
    transactionStarted = false;

    return res.status(201).json({
      status: 'success',
      message: 'Vente enregistrée avec succès.',
      recu: {
        vente_id: venteId,
        numero_facture: numeroFacture,
        date: new Date(),
        mode_paiement: modePaiement,
        total_a_payer: Number(montantTotalVente.toFixed(2)),

        ...(req.user.role === 'admin' && {
          cout_total_achat: Number(coutTotalAchat.toFixed(2)),
          benefice_brut: Number(beneficeBrut.toFixed(2)),
          taux_marge: `${margePourcentage.toFixed(1)} %`
        }),

        articles: lignesArticlesTraitees.map(article => ({
          produit_id: article.produit_id,
          nom: article.nom,
          quantite: article.quantite,
          prix_unitaire: article.prix_unitaire_vente,
          sous_total: Number(
            (article.quantite * article.prix_unitaire_vente).toFixed(2)
          )
        }))
      }
    });

  } catch (error) {
    if (connection && transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur createSale :', error);

    return res.status(500).json({
      status: 'error',
      message: error.message
    });

  } finally {
    if (connection) {
      connection.release();
    }
  }
};


// =====================================================
// 2. CONSULTER TOUTES LES VENTES
// =====================================================
exports.getAllSales = async (req, res) => {
  try {
    const { date_debut, date_fin, statut } = req.query;

    let query = `
      SELECT
        v.id,
        v.numero_facture,
        v.date_vente,
        v.montant_total,
        v.mode_paiement,
        v.statut,
        client.nom AS client_nom,
        admin.nom AS administrateur_vendeur,
        COALESCE(SUM(lv.cout_unitaire_achat * lv.quantite), 0)
          AS cout_total_achat,
        ROUND(
          v.montant_total -
          COALESCE(SUM(lv.cout_unitaire_achat * lv.quantite), 0),
          2
        ) AS benefice_brut
      FROM Ventes v
      LEFT JOIN Utilisateurs client
        ON v.client_id = client.id
      JOIN Utilisateurs admin
        ON v.administrateur_id = admin.id
      LEFT JOIN Lignes_vente lv
        ON v.id = lv.vente_id
      WHERE 1 = 1
    `;

    const params = [];

    if (statut) {
      query += ` AND v.statut = ?`;
      params.push(statut.toUpperCase());
    }

    if (date_debut) {
      query += ` AND DATE(v.date_vente) >= ?`;
      params.push(date_debut);
    }

    if (date_fin) {
      query += ` AND DATE(v.date_vente) <= ?`;
      params.push(date_fin);
    }

    query += `
      GROUP BY v.id
      ORDER BY v.date_vente DESC
    `;

    const [ventes] = await pool.query(query, params);

    const totalCA = ventes.reduce(
      (total, vente) => total + Number(vente.montant_total),
      0
    );

    const totalBenefice = ventes.reduce(
      (total, vente) => total + Number(vente.benefice_brut || 0),
      0
    );

    return res.status(200).json({
      status: 'success',
      total_ventes: ventes.length,
      cumul_chiffre_affaires: Number(totalCA.toFixed(2)),
      cumul_benefice_brut: Number(totalBenefice.toFixed(2)),
      data: ventes
    });

  } catch (error) {
    console.error('Erreur getAllSales :', error);

    return res.status(500).json({
      status: 'error',
      message: error.message
    });
  }
};


// =====================================================
// 3. CONSULTER UNE VENTE PAR SON IDENTIFIANT
// =====================================================
exports.getSaleById = async (req, res) => {
  try {
    const venteId = req.params.id;
    const estAdministrateur = req.user.role === 'admin';

    const [ventes] = await pool.query(`
      SELECT
        v.*,
        client.nom AS client_nom,
        client.email AS client_email,
        admin.nom AS administrateur_nom
      FROM Ventes v
      LEFT JOIN Utilisateurs client
        ON v.client_id = client.id
      JOIN Utilisateurs admin
        ON v.administrateur_id = admin.id
      WHERE v.id = ?
    `, [venteId]);

    if (ventes.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Facture introuvable.'
      });
    }

    const vente = ventes[0];

    // Un client ne peut consulter que ses propres factures
    if (
      !estAdministrateur &&
      Number(vente.client_id) !== Number(req.user.id)
    ) {
      return res.status(403).json({
        status: 'error',
        message: 'Accès refusé : vous ne pouvez pas consulter la facture d’un autre client.'
      });
    }

    // Récupérer les articles de la vente
    const [articles] = await pool.query(`
      SELECT
        lv.id,
        lv.produit_id,
        p.nom AS produit_nom,
        p.code_reference,
        lv.quantite,
        lv.prix_unitaire_vente,
        ${
          estAdministrateur
            ? `lv.cout_unitaire_achat,
               ROUND(
                 (lv.prix_unitaire_vente - lv.cout_unitaire_achat)
                 * lv.quantite,
                 2
               ) AS marge_ligne,`
            : ''
        }
        ROUND(
          lv.prix_unitaire_vente * lv.quantite,
          2
        ) AS sous_total
      FROM Lignes_vente lv
      JOIN Produits p
        ON lv.produit_id = p.id
      WHERE lv.vente_id = ?
    `, [venteId]);

    return res.status(200).json({
      status: 'success',
      data: {
        ...vente,
        articles
      }
    });

  } catch (error) {
    console.error('Erreur getSaleById :', error);

    return res.status(500).json({
      status: 'error',
      message: error.message
    });
  }
};


// =====================================================
// 4. CONSULTER L'HISTORIQUE DES ACHATS DU CLIENT
// =====================================================
exports.getMyPurchases = async (req, res) => {
  try {
    const [achats] = await pool.query(`
      SELECT
        v.id,
        v.numero_facture,
        v.date_vente,
        v.montant_total,
        v.mode_paiement,
        v.statut,
        COUNT(lv.id) AS total_articles
      FROM Ventes v
      LEFT JOIN Lignes_vente lv
        ON v.id = lv.vente_id
      WHERE v.client_id = ?
      GROUP BY v.id
      ORDER BY v.date_vente DESC
    `, [req.user.id]);

    return res.status(200).json({
      status: 'success',
      total_achats: achats.length,
      data: achats
    });

  } catch (error) {
    console.error('Erreur getMyPurchases :', error);

    return res.status(500).json({
      status: 'error',
      message: error.message
    });
  }
};


// =====================================================
// 5. ANNULER UNE VENTE
// =====================================================
exports.cancelSale = async (req, res) => {
  let connection;
  let transactionStarted = false;

  try {
    connection = await pool.getConnection();

    const venteId = req.params.id;

    await connection.beginTransaction();
    transactionStarted = true;

    const [ventes] = await connection.query(`
      SELECT id, numero_facture, statut
      FROM Ventes
      WHERE id = ?
      FOR UPDATE
    `, [venteId]);

    if (ventes.length === 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(404).json({
        status: 'error',
        message: 'Vente introuvable.'
      });
    }

    const vente = ventes[0];

    if (vente.statut === 'ANNULEE') {
      await connection.rollback();
      transactionStarted = false;

      return res.status(400).json({
        status: 'error',
        message: 'Cette vente a déjà été annulée.'
      });
    }

    // Modifier uniquement le statut.
    // Le trigger restaurer_stock_apres_annulation :
    // - remet automatiquement les quantités en stock ;
    // - ajoute les mouvements d'entrée correspondants.
    await connection.query(`
      UPDATE Ventes
      SET statut = 'ANNULEE'
      WHERE id = ?
    `, [venteId]);

    // Enregistrer l'annulation dans l'historique
    await connection.query(`
      INSERT INTO Historiques_actions (
        utilisateur_id,
        action,
        table_concernee,
        identifiant_enregistrement,
        nouvelles_donnees,
        adresse_ip
      )
      VALUES (
        ?, 'ANNULATION_VENTE', 'Ventes', ?,
        JSON_OBJECT('facture', ?),
        ?
      )
    `, [
      req.user.id,
      venteId,
      vente.numero_facture,
      req.ip || '127.0.0.1'
    ]);

    await connection.commit();
    transactionStarted = false;

    return res.status(200).json({
      status: 'success',
      message: `La vente ${vente.numero_facture} a été annulée. Le stock a été restauré automatiquement.`
    });

  } catch (error) {
    if (connection && transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur cancelSale :', error);

    return res.status(500).json({
      status: 'error',
      message: error.message
    });

  } finally {
    if (connection) {
      connection.release();
    }
  }
};
