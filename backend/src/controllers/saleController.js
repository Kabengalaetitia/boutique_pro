const pool = require('../config/db');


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

    // =====================================================
    // 1. VALIDATION DU PANIER
    // =====================================================

    if (!Array.isArray(articles) || articles.length === 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Le panier doit contenir au moins un article.'
      });
    }

    const modesValides = [
      'ESPECES',
      'MOBILE_MONEY',
      'CARTE',
      'AUTRE'
    ];

    const modePaiement = String(
      mode_paiement || ''
    ).toUpperCase();

    if (!modesValides.includes(modePaiement)) {
      return res.status(400).json({
        status: 'error',
        message: `Mode de paiement invalide. Choisissez parmi : ${modesValides.join(', ')}.`
      });
    }

    if (!req.user || !['admin', 'client'].includes(req.user.role)) {
      return res.status(403).json({
        status: 'error',
        message: 'Utilisateur non autorisé à effectuer cette opération.'
      });
    }

    // Regrouper les produits identiques.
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

      const nouvelleQuantite =
        (panier.get(produitId) || 0) + quantite;

      if (!Number.isSafeInteger(nouvelleQuantite)) {
        return res.status(400).json({
          status: 'error',
          message: 'Quantité totale invalide.'
        });
      }

      panier.set(produitId, nouvelleQuantite);
    }

    // =====================================================
    // 2. DEMARRER LA TRANSACTION
    // =====================================================

    await connection.beginTransaction();
    transactionStarted = true;

    // =====================================================
    // 3. DETERMINER L'ADMINISTRATEUR RESPONSABLE
    // =====================================================

    let administrateurId;

    if (req.user.role === 'admin') {
      administrateurId = req.user.id;
    } else {
      const [administrateurs] = await connection.query(`
        SELECT id
        FROM Utilisateurs
        WHERE role = 'admin'
          AND est_actif = 1
        ORDER BY id ASC
        LIMIT 1
      `);

      if (administrateurs.length === 0) {
        throw new Error(
          'Aucun administrateur actif ne peut enregistrer cette vente.'
        );
      }

      administrateurId = administrateurs[0].id;
    }

    // =====================================================
    // 4. DETERMINER ET VERIFIER LE CLIENT
    // =====================================================

    const clientIdFinal =
      req.user.role === 'client'
        ? req.user.id
        : (client_id || null);

    if (clientIdFinal !== null) {
      const [clients] = await connection.query(`
        SELECT id
        FROM Utilisateurs
        WHERE id = ?
          AND role = 'client'
          AND est_actif = 1
        FOR UPDATE
      `, [clientIdFinal]);

      if (clients.length === 0) {
        throw new Error(
          'Le client sélectionné est introuvable ou inactif.'
        );
      }
    }

    // =====================================================
    // 5. VERIFIER LES PRODUITS ET CALCULER LES MONTANTS
    // =====================================================

    const lignesArticlesTraitees = [];

    let montantTotalCentimes = 0;
    let coutTotalAchatCentimes = 0;

    // Verrouillage dans un ordre stable pour réduire
    // les risques de blocages entre transactions.
    const panierTrie = [...panier.entries()].sort(
      (a, b) => a[0] - b[0]
    );

    for (const [produitId, quantiteDemandee] of panierTrie) {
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
        throw new Error(
          `Produit introuvable (ID : ${produitId}).`
        );
      }

      const produit = produits[0];

      const stockActuel = Number(produit.stock_actuel);

      if (
        !Number.isSafeInteger(quantiteDemandee) ||
        !Number.isFinite(stockActuel) ||
        stockActuel < quantiteDemandee
      ) {
        throw new Error(
          `Stock insuffisant pour "${produit.nom}". Disponible : ${produit.stock_actuel}, demandé : ${quantiteDemandee}.`
        );
      }

      const prixVente = Number(produit.prix_vente);
      const prixAchat = Number(produit.prix_achat);

      if (
        !Number.isFinite(prixVente) ||
        !Number.isFinite(prixAchat) ||
        prixVente <= 0 ||
        prixAchat < 0
      ) {
        throw new Error(
          `Prix invalide pour le produit "${produit.nom}".`
        );
      }

      const prixVenteCentimes = Math.round(prixVente * 100);
      const prixAchatCentimes = Math.round(prixAchat * 100);

      if (
        !Number.isSafeInteger(prixVenteCentimes) ||
        !Number.isSafeInteger(prixAchatCentimes)
      ) {
        throw new Error(
          `Montant invalide pour le produit "${produit.nom}".`
        );
      }

      montantTotalCentimes +=
        prixVenteCentimes * quantiteDemandee;

      coutTotalAchatCentimes +=
        prixAchatCentimes * quantiteDemandee;

      if (
        !Number.isSafeInteger(montantTotalCentimes) ||
        !Number.isSafeInteger(coutTotalAchatCentimes)
      ) {
        throw new Error(
          'Le montant total de la vente est trop élevé.'
        );
      }

      lignesArticlesTraitees.push({
        produit_id: produit.id,
        nom: produit.nom,
        quantite: quantiteDemandee,
        stock_avant: stockActuel,
        prix_unitaire_vente: prixVenteCentimes / 100,
        cout_unitaire_achat: prixAchatCentimes / 100
      });
    }

    const montantTotalVente = montantTotalCentimes / 100;
    const coutTotalAchat = coutTotalAchatCentimes / 100;

    if (
      !Number.isSafeInteger(montantTotalCentimes) ||
      montantTotalCentimes <= 0
    ) {
      throw new Error(
        'Le montant total de la vente doit être strictement positif.'
      );
    }

    // =====================================================
    // 6. CREER LA VENTE
    // =====================================================

    const numeroFacture =
      `FAC-${new Date().getFullYear()}-${Date.now()}`;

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

    if (!venteId) {
      throw new Error(
        'Impossible de créer la vente.'
      );
    }

    // =====================================================
    // 7. INSERER LES LIGNES ET GERER LE STOCK
    // =====================================================

    for (const ligne of lignesArticlesTraitees) {
      const stockAvant = ligne.stock_avant;
      const stockApres = stockAvant - ligne.quantite;

      if (stockApres < 0) {
        throw new Error(
          `Stock insuffisant pour "${ligne.nom}".`
        );
      }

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

      const [miseAJourStock] = await connection.query(`
        UPDATE Produits
        SET stock_actuel = ?
        WHERE id = ?
          AND stock_actuel = ?
      `, [
        stockApres,
        ligne.produit_id,
        stockAvant
      ]);

      if (miseAJourStock.affectedRows !== 1) {
        throw new Error(
          `Impossible de mettre à jour le stock du produit "${ligne.nom}".`
        );
      }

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
        VALUES (?, 'SORTIE', 'VENTE', ?, ?, ?, ?)
      `, [
        ligne.produit_id,
        ligne.quantite,
        stockAvant,
        stockApres,
        administrateurId
      ]);
    }

    // =====================================================
    // 8. VERIFIER LA VENTE AVANT LE PAIEMENT
    // =====================================================

    const [ventesPaiement] = await connection.query(`
      SELECT montant_total, statut
      FROM Ventes
      WHERE id = ?
      FOR UPDATE
    `, [venteId]);

    if (ventesPaiement.length !== 1) {
      throw new Error(
        'Impossible de retrouver la vente pour enregistrer le paiement.'
      );
    }

    const ventePaiement = ventesPaiement[0];

    if (ventePaiement.statut !== 'COMPLETEE') {
      throw new Error(
        'Paiement interdit : la vente n’est pas complète.'
      );
    }

    const montantVenteVerifieCentimes = Math.round(
      Number(ventePaiement.montant_total) * 100
    );

    const montantPaiementTexte =
      montantTotalVente.toFixed(2);

    const montantPaiementCentimes = Math.round(
      Number(montantPaiementTexte) * 100
    );

    if (
      !Number.isSafeInteger(montantVenteVerifieCentimes) ||
      !Number.isSafeInteger(montantPaiementCentimes) ||
      montantPaiementCentimes <= 0
    ) {
      throw new Error(
        'Le montant du paiement doit être strictement positif et valide.'
      );
    }

    if (
      montantPaiementCentimes !==
      montantVenteVerifieCentimes
    ) {
      throw new Error(
        'Le montant du paiement ne correspond pas au total de la vente.'
      );
    }

    // =====================================================
    // 9. VERIFIER LE CUMUL DES PAIEMENTS
    // =====================================================

    const [paiementsExistants] = await connection.query(`
      SELECT COALESCE(SUM(montant), 0) AS total_deja_paye
      FROM Paiements
      WHERE vente_id = ?
    `, [venteId]);

    const montantDejaPayeCentimes = Math.round(
      Number(paiementsExistants[0].total_deja_paye) * 100
    );

    if (
      !Number.isSafeInteger(montantDejaPayeCentimes) ||
      montantDejaPayeCentimes + montantPaiementCentimes >
        montantVenteVerifieCentimes
    ) {
      throw new Error(
        'Le montant du paiement dépasse le montant total de la vente.'
      );
    }

    // =====================================================
    // 10. ENREGISTRER LE PAIEMENT
    // =====================================================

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
      montantPaiementTexte,
      modePaiement,
      reference_transaction || `PAY_${numeroFacture}`
    ]);

    // =====================================================
    // 11. CALCULER LE BENEFICE ET LA MARGE
    // =====================================================

    const beneficeBrutCentimes =
      montantTotalCentimes - coutTotalAchatCentimes;

    const beneficeBrut = beneficeBrutCentimes / 100;

    const margePourcentage =
      montantTotalCentimes > 0
        ? (beneficeBrutCentimes / montantTotalCentimes) * 100
        : 0;

    // =====================================================
    // 12. ENREGISTRER L'HISTORIQUE
    // =====================================================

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

    // =====================================================
    // 13. VALIDER LA TRANSACTION
    // =====================================================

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
        total_a_payer: montantTotalVente,

        ...(req.user.role === 'admin' && {
          cout_total_achat: coutTotalAchat,
          benefice_brut: beneficeBrut,
          taux_marge: `${margePourcentage.toFixed(1)} %`
        }),

        articles: lignesArticlesTraitees.map(article => ({
          produit_id: article.produit_id,
          nom: article.nom,
          quantite: article.quantite,
          prix_unitaire: article.prix_unitaire_vente,
          sous_total: Number(
            (
              article.quantite *
              article.prix_unitaire_vente
            ).toFixed(2)
          )
        }))
      }
    });

  } catch (error) {
    if (connection && transactionStarted) {
      try {
        await connection.rollback();
        transactionStarted = false;
      } catch (rollbackError) {
        console.error(
          'Erreur pendant le rollback de createSale :',
          rollbackError
        );
      }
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

        COALESCE(
          lv.cout_total_achat,
          0
        ) AS cout_total_achat,

        ROUND(
          v.montant_total -
          COALESCE(lv.cout_total_achat, 0),
          2
        ) AS benefice_brut

      FROM Ventes v

      LEFT JOIN Utilisateurs client
        ON v.client_id = client.id

      INNER JOIN Utilisateurs admin
        ON v.administrateur_id = admin.id

      LEFT JOIN (
        SELECT
          vente_id,
          SUM(
            cout_unitaire_achat * quantite
          ) AS cout_total_achat
        FROM Lignes_vente
        GROUP BY vente_id
      ) lv
        ON v.id = lv.vente_id

      WHERE 1 = 1
    `;

    const params = [];

    // Filtrer par statut
    if (statut) {
      query += ` AND v.statut = ?`;
      params.push(statut.toUpperCase());
    }

    // Filtrer par date de début
    if (date_debut) {
      query += ` AND DATE(v.date_vente) >= ?`;
      params.push(date_debut);
    }

    // Filtrer par date de fin
    if (date_fin) {
      query += ` AND DATE(v.date_vente) <= ?`;
      params.push(date_fin);
    }

    // Trier les ventes de la plus récente à la plus ancienne
    query += `
      ORDER BY v.date_vente DESC
    `;

    const [ventes] = await pool.query(query, params);

    // Calculer le chiffre d'affaires total
    const totalCA = ventes.reduce(
      (total, vente) =>
        total + Number(vente.montant_total || 0),
      0
    );

    // Calculer le bénéfice brut total
    const totalBenefice = ventes.reduce(
      (total, vente) =>
        total + Number(vente.benefice_brut || 0),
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
        COALESCE(lv.total_articles, 0) AS total_articles

      FROM Ventes v

      LEFT JOIN (
        SELECT
          vente_id,
          COUNT(*) AS total_articles
        FROM Lignes_vente
        GROUP BY vente_id
      ) lv
        ON v.id = lv.vente_id

      WHERE v.client_id = ?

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

    // Verrouiller la vente et récupérer son administrateur.
    const [ventes] = await connection.query(`
      SELECT
        id,
        numero_facture,
        statut,
        administrateur_id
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

    if (vente.statut !== 'COMPLETEE') {
      await connection.rollback();
      transactionStarted = false;

      return res.status(400).json({
        status: 'error',
        message: 'Seules les ventes terminées peuvent être annulées.'
      });
    }

    // Regrouper les quantités vendues par produit.
    // Le tri garantit un ordre stable de verrouillage.
    const [lignes] = await connection.query(`
      SELECT
        produit_id,
        SUM(quantite) AS quantite_totale
      FROM Lignes_vente
      WHERE vente_id = ?
      GROUP BY produit_id
      ORDER BY produit_id ASC
    `, [venteId]);

    if (lignes.length === 0) {
      throw new Error(
        'Impossible d’annuler cette vente : aucune ligne de vente trouvée.'
      );
    }

    // Restaurer le stock et enregistrer chaque mouvement.
    for (const ligne of lignes) {
      const produitId = Number(ligne.produit_id);
      const quantite = Number(ligne.quantite_totale);

      if (
        !Number.isInteger(produitId) ||
        !Number.isInteger(quantite) ||
        quantite <= 0
      ) {
        throw new Error(
          'Données de vente invalides lors de la restauration du stock.'
        );
      }

      // Verrouiller le produit.
      const [produits] = await connection.query(`
        SELECT id, stock_actuel
        FROM Produits
        WHERE id = ?
        FOR UPDATE
      `, [produitId]);

      if (produits.length === 0) {
        throw new Error(
          `Produit introuvable pendant la restauration (ID : ${produitId}).`
        );
      }

      const stockAvant = Number(produits[0].stock_actuel);
      const stockApres = stockAvant + quantite;

      // Mettre à jour le stock.
      const [miseAJourStock] = await connection.query(`
        UPDATE Produits
        SET stock_actuel = ?
        WHERE id = ? AND stock_actuel = ?
      `, [
        stockApres,
        produitId,
        stockAvant
      ]);

      if (miseAJourStock.affectedRows !== 1) {
        throw new Error(
          `Impossible de restaurer le stock du produit ${produitId}.`
        );
      }

      // Enregistrer le mouvement d'entrée.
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
        VALUES (?, 'ENTREE', 'ANNULATION_VENTE', ?, ?, ?, ?)
      `, [
        produitId,
        quantite,
        stockAvant,
        stockApres,
        vente.administrateur_id
      ]);
    }

    // Modifier le statut après la restauration du stock.
    await connection.query(`
      UPDATE Ventes
      SET statut = 'ANNULEE'
      WHERE id = ?
    `, [venteId]);

    // Enregistrer l'annulation dans l'historique.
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
      message: `La vente ${vente.numero_facture} a été annulée. Le stock a été restauré.`
    });

  } catch (error) {
    if (connection && transactionStarted) {
      await connection.rollback();
      transactionStarted = false;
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