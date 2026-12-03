const dotenv = require('dotenv');
dotenv.config();

// =====================================================
// PROTECTION : INTERDIRE LE SEED EN PRODUCTION
// =====================================================
const environnement = (process.env.NODE_ENV || 'development').toLowerCase();
const hoteDB = (process.env.DB_HOST || 'localhost').trim().toLowerCase();

if (
  environnement === 'production' ||
  !['localhost', '127.0.0.1', '::1'].includes(hoteDB)
) {
  console.error('❌ SEED INTERDIT : environnement de production ou base distante détecté.');
  process.exit(1);
}


const bcrypt = require('bcryptjs');
const pool = require('../config/db');

async function seedDatabase() {
  const connection = await pool.getConnection();

  try {
    console.log('🔄 Démarrage du peuplement de BOUTIQUE PRO...');

    // =====================================================
    // 1. NETTOYAGE DES ANCIENNES DONNEES
    // =====================================================

    console.log('🧹 Nettoyage des anciennes données...');

    // Désactiver temporairement les vérifications des clés étrangères
    await connection.query('SET FOREIGN_KEY_CHECKS = 0');

    // Vider les tables dans un ordre contrôlé
    const tables = [
      'Historiques_actions',
      'Depenses',
      'Paiements',
      'Lignes_vente',
      'Ventes',
      'Mouvements_stock',
      'Produits',
      'Fournisseurs',
      'Categories',
      'Utilisateurs'
    ];

    for (const table of tables) {
      await connection.query(`TRUNCATE TABLE \`${table}\``);
    }

    // Réactiver les clés étrangères
    await connection.query('SET FOREIGN_KEY_CHECKS = 1');

    // Les commandes TRUNCATE effectuent un commit implicite.
    // La transaction commence donc après le nettoyage.
    await connection.beginTransaction();

    console.log('✅ Tables nettoyées avec succès.');

    // =====================================================
    // 2. CREATION DES MOTS DE PASSE SECURISES
    // =====================================================

    console.log('🔐 Création des mots de passe sécurisés...');

    const motDePasseAdmin = await bcrypt.hash('Admin1234!', 10);
    const motDePasseClient = await bcrypt.hash('Client1234!', 10);

    // =====================================================
    // 3. INSERTION DES UTILISATEURS
    // =====================================================

    await connection.query(`
      INSERT INTO Utilisateurs
      (nom, email, mot_de_passe_hash, role, est_actif)
      VALUES
      ('Super Administrateur',
       'malik@boutiquepro.com', ?, 'admin', 1),

      ('Justin - Gestionnaire Stock',
       'justin@boutiquepro.com', ?, 'admin', 1),

      ('Jean',
       'jean@client.com', ?, 'client', 1),

      ('laetitia',
       'laetitia@client.com', ?, 'client', 1)
    `, [
      motDePasseAdmin,
      motDePasseAdmin,
      motDePasseClient,
      motDePasseClient
    ]);

    // Récupération des identifiants réels des utilisateurs
    const [utilisateurs] = await connection.query(`
      SELECT id, email
      FROM Utilisateurs
    `);

    const identifiantsUtilisateurs = {};

    for (const utilisateur of utilisateurs) {
      identifiantsUtilisateurs[utilisateur.email] = utilisateur.id;
    }

    const superAdminId =
      identifiantsUtilisateurs['malik@boutiquepro.com'];

    const sarahAdminId =
      identifiantsUtilisateurs['justin@boutiquepro.com'];

    const aliceClientId =
      identifiantsUtilisateurs['jean@client.com'];

    const marcClientId =
      identifiantsUtilisateurs['laetitia@client.com'];

    console.log('👤 4 utilisateurs créés.');
    console.log('   - 2 administrateurs actifs');
    console.log('   - 2 clients actifs');
    console.log('   - Quota des 5 administrateurs respecté.');

    // =====================================================
    // 4. INSERTION DES CATEGORIES
    // =====================================================

    await connection.query(`
      INSERT INTO Categories (nom, description)
      VALUES
      ('Informatique et PC',
       'Ordinateurs portables, composants et écrans'),

      ('Accessoires et Périphériques',
       'Souris, claviers, chargeurs et câbles'),

      ('Téléphonie',
       'Smartphones et protections'),

      ('Bagagerie et Rangement',
       'Sacs à dos antichoc et housses'),

      ('Audio',
       'Casques sans fil, écouteurs et enceintes')
    `);

    const [categories] = await connection.query(`
      SELECT id, nom FROM Categories
    `);

    const identifiantsCategories = {};

    for (const categorie of categories) {
      identifiantsCategories[categorie.nom] = categorie.id;
    }

    console.log('🏷️ 5 catégories créées.');

    // =====================================================
    // 5. INSERTION DES FOURNISSEURS
    // =====================================================

    await connection.query(`
      INSERT INTO Fournisseurs
      (nom, personne_contact, telephone)
      VALUES
      ('Grossiste Tech Europe',
       'Jean Valjean', '+243811172'),

      ('Accessoires Distribution',
       'Claire Martin', '+24388084206')
    `);

    const [fournisseurs] = await connection.query(`
      SELECT id, nom FROM Fournisseurs
    `);

    const identifiantsFournisseurs = {};

    for (const fournisseur of fournisseurs) {
      identifiantsFournisseurs[fournisseur.nom] = fournisseur.id;
    }

    const fournisseurTechId =
      identifiantsFournisseurs['Grossiste Tech Europe'];

    const fournisseurAccessoiresId =
      identifiantsFournisseurs['Accessoires Distribution'];

    console.log('🚚 2 fournisseurs créés.');

    // =====================================================
    // 6. INSERTION DES PRODUITS
    // Les stocks représentent les quantités AVANT les ventes.
    // =====================================================

    await connection.query(`
      INSERT INTO Produits
      (
        nom,
        code_reference,
        categorie_id,
        prix_achat,
        prix_vente,
        stock_actuel,
        seuil_alerte
      )
      VALUES

      (
        'Clavier Mécanique RGB Pro',
        'ACC-CLAV-01',
        ?, 35.00, 69.90, 20, 5
      ),

      (
        'Souris Ergonomique Sans Fil',
        'ACC-SOUR-02',
        ?, 12.50, 29.90, 25, 6
      ),

      (
        'Casque Audio Bluetooth ANC',
        'AUD-CASQ-03',
        ?, 45.00, 89.00, 10, 4
      ),

      (
        'Écran 27 pouces 144Hz IPS',
        'INF-ECR-04',
        ?, 120.00, 199.00, 7, 3
      ),

      (
        'Sac à dos PC Étanche 15.6 pouces',
        'BAG-SAC-05',
        ?, 18.00, 45.00, 3, 5
      ),

      (
        'Câble USB-C Tressé 2m',
        'ACC-CAB-06',
        ?, 2.50, 9.90, 50, 10
      ),

      (
        'Support PC Portable Aluminium',
        'INF-SUP-07',
        ?, 14.00, 34.50, 15, 5
      ),

      (
        'Powerbank 20 000 mAh FastCharge',
        'TEL-BAT-08',
        ?, 16.00, 39.90, 12, 4
      )
    `, [
      identifiantsCategories['Accessoires et Périphériques'],
      identifiantsCategories['Accessoires et Périphériques'],
      identifiantsCategories['Audio'],
      identifiantsCategories['Informatique et PC'],
      identifiantsCategories['Bagagerie et Rangement'],
      identifiantsCategories['Accessoires et Périphériques'],
      identifiantsCategories['Informatique et PC'],
      identifiantsCategories['Téléphonie']
    ]);

    const [produits] = await connection.query(`
      SELECT id, code_reference FROM Produits
    `);

    const identifiantsProduits = {};

    for (const produit of produits) {
      identifiantsProduits[produit.code_reference] = produit.id;
    }

    console.log('📦 8 produits créés.');

    // =====================================================
    // 7. ENREGISTREMENT DES STOCKS INITIAUX
    // =====================================================

    // Ces mouvements enregistrent les quantités initiales.
    // Ils ne modifient pas le stock car celui-ci a déjà été
    // renseigné lors de la création des produits.

    const stocksInitiaux = [
      ['ACC-CLAV-01', 20, fournisseurTechId],
      ['ACC-SOUR-02', 25, fournisseurAccessoiresId],
      ['AUD-CASQ-03', 10, fournisseurTechId],
      ['INF-ECR-04', 7, fournisseurTechId],
      ['BAG-SAC-05', 3, fournisseurAccessoiresId],
      ['ACC-CAB-06', 50, fournisseurAccessoiresId],
      ['INF-SUP-07', 15, fournisseurTechId],
      ['TEL-BAT-08', 12, fournisseurTechId]
    ];

    for (const [reference, quantite, fournisseurId] of stocksInitiaux) {

      await connection.query(`
        INSERT INTO Mouvements_stock
        (
          produit_id,
          type_mouvement,
          motif,
          quantite,
          stock_avant,
          stock_apres,
          administrateur_id,
          fournisseur_id
        )
        VALUES (?, 'ENTREE', 'STOCK_INITIAL', ?, 0, ?, ?, ?)
      `, [
        identifiantsProduits[reference],
        quantite,
        quantite,
        superAdminId,
        fournisseurId
      ]);
    }

    console.log('📊 8 mouvements de stock initiaux enregistrés.');

    // =====================================================
    // 8. CREATION D'UNE VENTE DE DEMONSTRATION
    // =====================================================

    // Vente : 2 claviers + 1 souris vendus à Alice par Sarah.

    const montantVente1 = (69.90 * 2) + 29.90;

    const [resultatVente] = await connection.query(`
      INSERT INTO Ventes
      (
        numero_facture,
        client_id,
        administrateur_id,
        montant_total,
        mode_paiement,
        statut
      )
      VALUES (
        'FAC-2026-001',
        ?, ?, ?,
        'CARTE',
        'COMPLETEE'
      )
    `, [
      aliceClientId,
      sarahAdminId,
      montantVente1
    ]);

    const venteId = resultatVente.insertId;

    // =====================================================
    // 9. INSERTION DES LIGNES DE VENTE
    // =====================================================

    // IMPORTANT :
    // Le trigger diminuer_stock_apres_vente va automatiquement :
    // 1. Diminuer le stock des produits.
    // 2. Créer les mouvements de sortie correspondants.
    //
    // Il ne faut donc PAS ajouter manuellement ces sorties.

    await connection.query(`
      INSERT INTO Lignes_vente
      (
        vente_id,
        produit_id,
        quantite,
        prix_unitaire_vente,
        cout_unitaire_achat
      )
      VALUES
      (?, ?, 2, 69.90, 35.00),
      (?, ?, 1, 29.90, 12.50)
    `, [
      venteId,
      identifiantsProduits['ACC-CLAV-01'],
      venteId,
      identifiantsProduits['ACC-SOUR-02']
    ]);

    console.log('🧾 Vente FAC-2026-001 enregistrée.');
    console.log('   - 2 claviers vendus');
    console.log('   - 1 souris vendue');
    console.log('   - Montant total : ' + montantVente1.toFixed(2));
    console.log('   - Stock diminué automatiquement par les triggers.');

    // =====================================================
    // 10. ENREGISTREMENT DU PAIEMENT
    // =====================================================

    await connection.query(`
      INSERT INTO Paiements
      (
        vente_id,
        montant,
        moyen_paiement,
        reference_transaction
      )
      VALUES (
        ?,
        ?,
        'CARTE_BANCAIRE',
        'CB_TRANS_998877'
      )
    `, [
      venteId,
      montantVente1
    ]);

    console.log('💳 Paiement de la vente enregistré.');

    // =====================================================
    // 11. SORTIE EXCEPTIONNELLE : CASSE D'UN SAC
    // =====================================================

    const sacId = identifiantsProduits['BAG-SAC-05'];

    // Récupérer le stock actuel du sac
    const [stockSac] = await connection.query(`
      SELECT stock_actuel
      FROM Produits
      WHERE id = ?
      FOR UPDATE
    `, [sacId]);

    const ancienStockSac = stockSac[0].stock_actuel;
    const nouveauStockSac = ancienStockSac - 1;

    // Vérifier que le stock est suffisant
    if (ancienStockSac < 1) {
      throw new Error('Stock insuffisant pour enregistrer la casse du sac.');
    }

    // Mettre à jour le stock
    await connection.query(`
      UPDATE Produits
      SET stock_actuel = ?
      WHERE id = ?
    `, [
      nouveauStockSac,
      sacId
    ]);

    // Enregistrer le mouvement correspondant
    await connection.query(`
      INSERT INTO Mouvements_stock
      (
        produit_id,
        type_mouvement,
        motif,
        quantite,
        stock_avant,
        stock_apres,
        administrateur_id
      )
      VALUES (
        ?,
        'SORTIE',
        'DOMMAGE_CASSE_RAYURE',
        1,
        ?,
        ?,
        ?
      )
    `, [
      sacId,
      ancienStockSac,
      nouveauStockSac,
      sarahAdminId
    ]);

    console.log('⚠️ Casse enregistrée : 1 sac retiré du stock.');

    // =====================================================
    // 12. ENREGISTREMENT D'UNE DEPENSE
    // =====================================================

    await connection.query(`
      INSERT INTO Depenses
      (
        motif,
        montant,
        categorie,
        administrateur_id
      )
      VALUES (
        'Abonnement Internet Boutique',
        45.00,
        'Télécommunications et Réseau',
        ?
      )
    `, [
      superAdminId
    ]);

    console.log('💰 Dépense opérationnelle enregistrée.');

    // =====================================================
    // 13. JOURNAL D'AUDIT INITIAL
    // =====================================================

    await connection.query(`
      INSERT INTO Historiques_actions
      (
        utilisateur_id,
        action,
        table_concernee,
        identifiant_enregistrement,
        nouvelles_donnees,
        adresse_ip
      )
      VALUES (
        ?,
        'INITIALISATION_SYSTEME',
        'SYSTEME',
        NULL,
        JSON_OBJECT(
          'version', '1.0.0',
          'statut', 'Pret pour examen'
        ),
        '127.0.0.1'
      )
    `, [
      superAdminId
    ]);

    console.log('📋 Journal d’audit initial enregistré.');

    // =====================================================
    // 14. VALIDATION DE LA TRANSACTION
    // =====================================================

    await connection.commit();

    console.log('');
    console.log('==============================================');
    console.log('✅ BASE BOUTIQUE PRO INITIALISÉE AVEC SUCCÈS');
    console.log('==============================================');

    console.log('');
    console.log('🔑 IDENTIFIANTS DE CONNEXION :');

    console.log('');
    console.log('ADMINISTRATEUR 1');
    console.log('Email : malik@boutiquepro.com');
    console.log('Mot de passe : Admin1234!');

    console.log('');
    console.log('ADMINISTRATRICE 2');
    console.log('Email : justin@boutiquepro.com');
    console.log('Mot de passe : Admin1234!');

    console.log('');
    console.log('CLIENT 1');
    console.log('Email : jean@client.com');
    console.log('Mot de passe : Client1234!');

    console.log('');
    console.log('CLIENT 2');
    console.log('Email : laetitia@client.com');
    console.log('Mot de passe : Client1234!');

    console.log('');
    console.log('==============================================');

    console.log('📦 STOCKS FINAUX :');
    console.log('Claviers : 18');
    console.log('Souris : 24');
    console.log('Casques : 10');
    console.log('Écrans : 7');
    console.log('Sacs : 2 (alerte de stock)');
    console.log('Câbles : 50');
    console.log('Supports PC : 15');
    console.log('Powerbanks : 12');

    console.log('==============================================');

  } catch (error) {

    // Annuler toutes les opérations de la transaction
    await connection.rollback();

    console.error('');
    console.error('❌ ERREUR LORS DU PEUPLEMENT DE LA BASE :');
    console.error(error);

    process.exitCode = 1;

  } finally {

    // Toujours réactiver les clés étrangères pour cette connexion
    await connection.query('SET FOREIGN_KEY_CHECKS = 1');

    connection.release();

    console.log('');
    console.log('🔒 Connexion à la base de données libérée.');
  }
}

seedDatabase();
