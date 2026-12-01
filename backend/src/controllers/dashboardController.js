
const pool = require('../config/db');

// =====================================================
// 1. SYNTHÈSE DES INDICATEURS DU TABLEAU DE BORD
// =====================================================

exports.getDashboardSummary = async (req, res) => {
  try {
    // Les calculs sont séparés pour éviter de multiplier
    // le montant d'une vente lorsqu'elle contient plusieurs lignes.
    const [todayStats] = await pool.query(`
      SELECT
        (
          SELECT COUNT(*)
          FROM Ventes
          WHERE DATE(date_vente) = CURRENT_DATE
            AND statut = 'COMPLETEE'
        ) AS nombre_ventes_jour,

        (
          SELECT COALESCE(SUM(montant_total), 0)
          FROM Ventes
          WHERE DATE(date_vente) = CURRENT_DATE
            AND statut = 'COMPLETEE'
        ) AS ca_jour,

        (
          SELECT COALESCE(SUM(lv.cout_unitaire_achat * lv.quantite), 0)
          FROM Lignes_vente lv
          INNER JOIN Ventes v ON v.id = lv.vente_id
          WHERE DATE(v.date_vente) = CURRENT_DATE
            AND v.statut = 'COMPLETEE'
        ) AS cogs_jour
    `);

    const [monthStats] = await pool.query(`
      SELECT
        (
          SELECT COUNT(*)
          FROM Ventes
          WHERE MONTH(date_vente) = MONTH(CURRENT_DATE)
            AND YEAR(date_vente) = YEAR(CURRENT_DATE)
            AND statut = 'COMPLETEE'
        ) AS nombre_ventes_mois,

        (
          SELECT COALESCE(SUM(montant_total), 0)
          FROM Ventes
          WHERE MONTH(date_vente) = MONTH(CURRENT_DATE)
            AND YEAR(date_vente) = YEAR(CURRENT_DATE)
            AND statut = 'COMPLETEE'
        ) AS ca_mois,

        (
          SELECT COALESCE(SUM(lv.cout_unitaire_achat * lv.quantite), 0)
          FROM Lignes_vente lv
          INNER JOIN Ventes v ON v.id = lv.vente_id
          WHERE MONTH(v.date_vente) = MONTH(CURRENT_DATE)
            AND YEAR(v.date_vente) = YEAR(CURRENT_DATE)
            AND v.statut = 'COMPLETEE'
        ) AS cogs_mois
    `);

    // Dépenses du mois
    const [expensesStats] = await pool.query(`
      SELECT COALESCE(SUM(montant), 0) AS total_depenses_mois
      FROM Depenses
      WHERE MONTH(date_depense) = MONTH(CURRENT_DATE)
        AND YEAR(date_depense) = YEAR(CURRENT_DATE)
    `);

    // État et valorisation du stock
    const [stockValuation] = await pool.query(`
      SELECT
        COUNT(id) AS total_references,
        COALESCE(SUM(stock_actuel), 0) AS quantite_totale_articles,
        COALESCE(SUM(stock_actuel * prix_achat), 0)
          AS valeur_stock_cout_achat,
        COALESCE(SUM(stock_actuel * prix_vente), 0)
          AS valeur_stock_potentiel_vente,
        COUNT(
          CASE
            WHEN stock_actuel <= seuil_alerte THEN 1
          END
        ) AS nb_produits_alerte_stock
      FROM Produits
    `);

    // Calculs financiers
    const today = todayStats[0];
    const month = monthStats[0];
    const stock = stockValuation[0];

    const caJour = Number(today.ca_jour);
    const cogsJour = Number(today.cogs_jour);
    const beneficeBrutJour = caJour - cogsJour;

    const caMois = Number(month.ca_mois);
    const cogsMois = Number(month.cogs_mois);
    const beneficeBrutMois = caMois - cogsMois;

    const depensesMois = Number(
      expensesStats[0].total_depenses_mois
    );

    const beneficeNetMois = beneficeBrutMois - depensesMois;

    const valeurAchat = Number(stock.valeur_stock_cout_achat);
    const valeurVente = Number(stock.valeur_stock_potentiel_vente);

    // Réponse envoyée à Flutter
    return res.status(200).json({
      status: 'success',

      indicateurs_du_jour: {
        nombre_ventes: Number(today.nombre_ventes_jour),
        chiffre_affaires: caJour,
        cout_marchandises_vendues: cogsJour,
        benefice_brut: Number(beneficeBrutJour.toFixed(2)),
        taux_marge_brute: caJour > 0
          ? `${((beneficeBrutJour / caJour) * 100).toFixed(1)} %`
          : '0 %'
      },

      indicateurs_du_mois: {
        nombre_ventes: Number(month.nombre_ventes_mois),
        chiffre_affaires: caMois,
        cout_marchandises_vendues: cogsMois,
        benefice_brut: Number(beneficeBrutMois.toFixed(2)),
        depenses_exploitation: depensesMois,
        benefice_net: Number(beneficeNetMois.toFixed(2)),
        rentabilite_nette: caMois > 0
          ? `${((beneficeNetMois / caMois) * 100).toFixed(1)} %`
          : '0 %'
      },

      etat_du_stock: {
        references_actives: Number(stock.total_references),
        quantite_physique_totale: Number(stock.quantite_totale_articles),
        valeur_immobilisee_achat: Number(valeurAchat.toFixed(2)),
        valeur_marchande_vente: Number(valeurVente.toFixed(2)),
        plus_value_latente: Number((valeurVente - valeurAchat).toFixed(2)),
        articles_en_alerte: Number(stock.nb_produits_alerte_stock)
      }
    });

  } catch (error) {
    console.error('Erreur dashboard :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors du chargement des indicateurs du tableau de bord.'
    });
  }
};


// =====================================================
// 2. TOP 5 DES PRODUITS LES PLUS VENDUS
// =====================================================

exports.getTopProducts = async (req, res) => {
  try {
    const [topSelling] = await pool.query(`
      SELECT
        p.id,
        p.nom,
        p.code_reference,
        c.nom AS categorie_nom,

        COALESCE(SUM(lv.quantite), 0) AS total_unites_vendues,

        COALESCE(
          SUM(lv.prix_unitaire_vente * lv.quantite), 0
        ) AS ca_genere,

        COALESCE(
          SUM(
            (lv.prix_unitaire_vente - lv.cout_unitaire_achat)
            * lv.quantite
          ), 0
        ) AS benefice_genere

      FROM Produits p

      LEFT JOIN Categories c
        ON p.categorie_id = c.id

      INNER JOIN Lignes_vente lv
        ON p.id = lv.produit_id

      INNER JOIN Ventes v
        ON lv.vente_id = v.id

      WHERE v.statut = 'COMPLETEE'

      GROUP BY
        p.id,
        p.nom,
        p.code_reference,
        c.nom

      ORDER BY total_unites_vendues DESC
      LIMIT 5
    `);

    return res.status(200).json({
      status: 'success',
      total: topSelling.length,
      top_ventes: topSelling
    });

  } catch (error) {
    console.error('Erreur classement des produits :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors du classement des produits.'
    });
  }
};
