
const PDFDocument = require('pdfkit');
const pool = require('../config/db');

// =====================================================
// 1. GÉNÉRATION DU BILAN COMPTABLE ET FINANCIER EN PDF
// =====================================================

exports.getFinancialReportPDF = async (req, res) => {
  try {

    // Récupération des ventes terminées
    const [sales] = await pool.query(`
      SELECT
        v.id,
        v.numero_facture,
        v.date_vente,
        v.montant_total,
        v.mode_paiement,

        COALESCE(u.nom, 'Client Comptoir') AS client_nom,

        COALESCE(
          SUM(lv.cout_unitaire_achat * lv.quantite),
          0
        ) AS cout_achat,

        (
          v.montant_total -
          COALESCE(
            SUM(lv.cout_unitaire_achat * lv.quantite),
            0
          )
        ) AS benefice_brut

      FROM Ventes v

      LEFT JOIN Utilisateurs u
        ON v.client_id = u.id

      INNER JOIN Lignes_vente lv
        ON v.id = lv.vente_id

      WHERE v.statut = 'COMPLETEE'

      GROUP BY
        v.id,
        v.numero_facture,
        v.date_vente,
        v.montant_total,
        v.mode_paiement,
        u.nom

      ORDER BY v.date_vente DESC
    `);

    // Récupération du total des dépenses
    const [expenses] = await pool.query(`
      SELECT
        COALESCE(SUM(montant), 0) AS total
      FROM Depenses
    `);

    const totalExpenses = Number(expenses[0].total);

    // Calcul des indicateurs financiers
    const totalCA = sales.reduce(
      (acc, s) => acc + Number(s.montant_total),
      0
    );

    const totalCOGS = sales.reduce(
      (acc, s) => acc + Number(s.cout_achat),
      0
    );

    const totalGrossProfit = totalCA - totalCOGS;

    const totalNetProfit = totalGrossProfit - totalExpenses;

    // =====================================================
    // CRÉATION DU DOCUMENT PDF
    // =====================================================

    const doc = new PDFDocument({
      margin: 40,
      size: 'A4',
      bufferPages: true
    });

    res.setHeader('Content-Type', 'application/pdf');

    res.setHeader(
      'Content-Disposition',
      'inline; filename="rapport_financier_boutique_pro.pdf"'
    );

    doc.pipe(res);

    // En-tête
    doc.rect(40, 40, 515, 65).fill('#0A192F');

    doc.fillColor('#FFFFFF')
      .fontSize(20)
      .font('Helvetica-Bold')
      .text('BOUTIQUE PRO - BILAN FINANCIER', 55, 55);

    doc.fontSize(10)
      .font('Helvetica')
      .text(
        `Document généré le ${new Date().toLocaleDateString('fr-FR')} à ${new Date().toLocaleTimeString('fr-FR')}`,
        55,
        82
      );

    // =====================================================
    // SYNTHÈSE FINANCIÈRE
    // =====================================================

    doc.fillColor('#0A192F')
      .fontSize(14)
      .font('Helvetica-Bold')
      .text('1. Synthèse Exécutive de Rentabilité', 40, 125);

    doc.rect(40, 145, 515, 105)
      .fill('#F8FAFC')
      .stroke('#CBD5E1');

    doc.fillColor('#334155')
      .fontSize(11)
      .font('Helvetica');

    doc.text('Chiffre d\'Affaires Total :', 55, 160);

    doc.font('Helvetica-Bold')
      .text(`${totalCA.toFixed(2)} $`, 260, 160);

    doc.font('Helvetica')
      .text('Coût des Marchandises Vendues :', 55, 180);

    doc.font('Helvetica-Bold')
      .text(`- ${totalCOGS.toFixed(2)} $`, 260, 180);

    doc.font('Helvetica')
      .text('Bénéfice Brut :', 55, 200);

    doc.fillColor('#16A34A')
      .font('Helvetica-Bold')
      .text(`${totalGrossProfit.toFixed(2)} $`, 260, 200);

    doc.fillColor('#334155')
      .font('Helvetica')
      .text('Dépenses d\'Exploitation :', 55, 220);

    doc.font('Helvetica-Bold')
      .text(`- ${totalExpenses.toFixed(2)} $`, 260, 220);

    doc.fillColor('#0284C7')
      .fontSize(12)
      .text('BÉNÉFICE NET FINAL :', 365, 185);

    doc.fontSize(16)
      .text(`${totalNetProfit.toFixed(2)} $`, 365, 205);

    // =====================================================
    // TABLEAU DES VENTES
    // =====================================================

    doc.fillColor('#0A192F')
      .fontSize(14)
      .font('Helvetica-Bold')
      .text('2. Détail des Ventes Enregistrées', 40, 275);

    let y = 300;

    // Fonction pour afficher l'en-tête du tableau
    const afficherEnteteTableau = () => {
      doc.rect(40, y, 515, 22).fill('#E2E8F0');

      doc.fillColor('#1E293B')
        .fontSize(9)
        .font('Helvetica-Bold');

      doc.text('Facture', 50, y + 6);
      doc.text('Date', 140, y + 6);
      doc.text('Client', 210, y + 6);
      doc.text('Paiement', 310, y + 6);
      doc.text('Total', 405, y + 6);
      doc.text('Bénéfice', 475, y + 6);

      y += 28;
    };

    afficherEnteteTableau();

    doc.font('Helvetica').fontSize(8);

    // Affichage des ventes
    sales.forEach((s) => {

      // Nouvelle page si nécessaire
      if (y > 740) {
        doc.addPage();
        y = 50;
        afficherEnteteTableau();
        doc.font('Helvetica').fontSize(8);
      }

      doc.fillColor('#475569');

      doc.text(String(s.numero_facture), 50, y, {
        width: 85,
        ellipsis: true
      });

      doc.text(
        new Date(s.date_vente).toLocaleDateString('fr-FR'),
        140,
        y
      );

      doc.text(String(s.client_nom).substring(0, 15), 210, y);

      doc.text(String(s.mode_paiement), 310, y, {
        width: 85,
        ellipsis: true
      });

      doc.text(
        `${Number(s.montant_total).toFixed(2)} $`,
        405,
        y
      );

      doc.fillColor('#16A34A')
        .text(
          `${Number(s.benefice_brut).toFixed(2)} $`,
          475,
          y
        );

      doc.moveTo(40, y + 14)
        .lineTo(555, y + 14)
        .strokeColor('#F1F5F9')
        .stroke();

      y += 22;
    });

    // Message si aucune vente
    if (sales.length === 0) {
      doc.fillColor('#64748B')
        .fontSize(10)
        .text('Aucune vente terminée enregistrée.', 50, y);
    }

    // =====================================================
    // PIED DE PAGE SUR TOUTES LES PAGES
    // =====================================================

    const pages = doc.bufferedPageRange();

    for (let i = 0; i < pages.count; i++) {
      doc.switchToPage(pages.start + i);

      doc.fontSize(8)
        .fillColor('#94A3B8')
        .text(
          'Boutique Pro - Système de gestion commerciale - Document confidentiel',
          40,
          780,
          {
            align: 'center',
            width: 515
          }
        );
    }

    doc.end();

  } catch (error) {
    console.error('Erreur génération bilan PDF :', error);

    if (!res.headersSent) {
      res.status(500).json({
        status: 'error',
        message: 'Erreur lors de la génération du bilan financier.'
      });
    }
  }
};


// =====================================================
// 2. GÉNÉRATION DU REÇU DE CAISSE INDIVIDUEL EN PDF
// =====================================================

exports.getInvoiceReceiptPDF = async (req, res) => {
  try {

    const saleId = Number(req.params.id);

    // Vérification de l'identifiant de vente
    if (!Number.isInteger(saleId) || saleId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant de vente invalide.'
      });
    }

    // Récupération de la vente
    const [sales] = await pool.query(`
      SELECT
        v.*,

        COALESCE(u.nom, 'Client Comptoir') AS client_nom,

        a.nom AS caissier_nom

      FROM Ventes v

      LEFT JOIN Utilisateurs u
        ON v.client_id = u.id

      INNER JOIN Utilisateurs a
        ON v.administrateur_id = a.id

      WHERE v.id = ?
    `, [saleId]);

    if (sales.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Facture introuvable.'
      });
    }

    const sale = sales[0];
    // Vérifier les droits d'accès à la facture
const estAdministrateur = req.user.role === 'admin';

if (
  !estAdministrateur &&
  Number(sale.client_id) !== Number(req.user.id)
) {
  return res.status(403).json({
    status: 'error',
    message: 'Vous n’êtes pas autorisé à consulter cette facture.'
  });
}

    // Récupération des produits vendus
    const [items] = await pool.query(`
      SELECT
        lv.id,
        lv.produit_id,
        lv.quantite,
        lv.prix_unitaire_vente,
        lv.cout_unitaire_achat,

        p.nom AS produit_nom

      FROM Lignes_vente lv

      INNER JOIN Produits p
        ON lv.produit_id = p.id

      WHERE lv.vente_id = ?
    `, [saleId]);

    // Création du ticket PDF
    const doc = new PDFDocument({
      margin: 30,
      size: [280, 500]
    });

    res.setHeader('Content-Type', 'application/pdf');

    res.setHeader(
      'Content-Disposition',
      `inline; filename="recu_${sale.numero_facture}.pdf"`
    );

    doc.pipe(res);

    // =====================================================
    // EN-TÊTE DU REÇU
    // =====================================================

    doc.fillColor('#0A192F')
      .fontSize(16)
      .font('Helvetica-Bold')
      .text('BOUTIQUE PRO', {
        align: 'center'
      });

    doc.fontSize(9)
      .font('Helvetica')
      .text('Ticket de Caisse et Reçu Numérique', {
        align: 'center'
      });

    doc.moveDown(0.5);

    doc.fillColor('#334155')
      .text(`Facture : ${sale.numero_facture}`, {
        align: 'center'
      });

    doc.text(
      `Date : ${new Date(sale.date_vente).toLocaleString('fr-FR')}`,
      {
        align: 'center'
      }
    );

    doc.text(`Client : ${sale.client_nom}`, {
      align: 'center'
    });

    doc.text(`Vendeur : ${sale.caissier_nom}`, {
      align: 'center'
    });

    doc.moveDown(0.5);

    doc.moveTo(30, doc.y)
      .lineTo(250, doc.y)
      .stroke();

    doc.moveDown(0.5);

    // =====================================================
    // DÉTAIL DES PRODUITS
    // =====================================================

    items.forEach((item) => {

      const quantite = Number(item.quantite);
      const prix = Number(item.prix_unitaire_vente);
      const totalLigne = quantite * prix;

      doc.fontSize(9)
        .font('Helvetica-Bold')
        .fillColor('#0A192F')
        .text(item.produit_nom, {
          width: 220
        });

      doc.font('Helvetica')
        .fillColor('#334155')
        .text(
          `${quantite} x ${prix.toFixed(2)} $ = ${totalLigne.toFixed(2)} $`,
          {
            align: 'right'
          }
        );

      doc.moveDown(0.4);
    });

    // =====================================================
    // TOTAL ET MODE DE PAIEMENT
    // =====================================================

    doc.moveDown(0.5);

    doc.moveTo(30, doc.y)
      .lineTo(250, doc.y)
      .stroke();

    doc.moveDown(0.5);

    doc.fontSize(12)
      .font('Helvetica-Bold')
      .fillColor('#0A192F')
      .text(
        `TOTAL : ${Number(sale.montant_total).toFixed(2)} $`,
        {
          align: 'right'
        }
      );

    doc.fontSize(9)
      .font('Helvetica')
      .fillColor('#334155')
      .text(
        `Règlement : ${sale.mode_paiement}`,
        {
          align: 'right'
        }
      );

    doc.text(
      `Statut : ${sale.statut}`,
      {
        align: 'right'
      }
    );

    doc.moveDown(1);

    // =====================================================
    // MESSAGE DE FIN
    // =====================================================

    doc.fontSize(9)
      .fillColor('#64748B')
      .text(
        'Merci de votre confiance ! À bientôt.',
        {
          align: 'center'
        }
      );

    doc.end();

  } catch (error) {
    console.error('Erreur génération reçu PDF :', error);

    if (!res.headersSent) {
      res.status(500).json({
        status: 'error',
        message: 'Erreur lors de la génération du reçu.'
      });
    }
  }
};
