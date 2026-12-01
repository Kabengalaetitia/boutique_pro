
const bcrypt = require('bcryptjs');
const pool = require('../config/db');

// =====================================================
// 1. LISTER TOUS LES ADMINISTRATEURS
// =====================================================

exports.getAllAdmins = async (req, res) => {
  try {
    const [admins] = await pool.query(`
      SELECT
        id,
        nom,
        email,
        role,
        est_actif,
        date_creation
      FROM Utilisateurs
      WHERE role = 'admin'
      ORDER BY id ASC
    `);

    // Calcul du nombre d'administrateurs actifs
    const activeCount = admins.filter(
      admin => Number(admin.est_actif) === 1
    ).length;

    // Calcul des places disponibles
    const remainingSlots = Math.max(0, 5 - activeCount);

    return res.status(200).json({
      status: 'success',
      total_admins: admins.length,
      active_admins_count: activeCount,
      quota_max: 5,
      slots_disponibles: remainingSlots,
      data: admins
    });

  } catch (error) {
    console.error('Erreur liste administrateurs :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération des administrateurs.'
    });
  }
};


// =====================================================
// 2. CRÉER UN NOUVEL ADMINISTRATEUR
// =====================================================

exports.createAdmin = async (req, res) => {
  const connection = await pool.getConnection();
  let transactionStarted = false;

  try {
    const { nom, email, password } = req.body;

    // Vérification des champs obligatoires
    if (!nom || !email || !password) {
      return res.status(400).json({
        status: 'error',
        message: 'Nom, email et mot de passe requis.'
      });
    }

    if (password.length < 6) {
      return res.status(400).json({
        status: 'error',
        message: 'Le mot de passe doit comporter au moins 6 caractères.'
      });
    }

    const nomAdmin = nom.trim();
    const emailAdmin = email.toLowerCase().trim();

    await connection.beginTransaction();
    transactionStarted = true;

    // Verrouiller la ligne de contrôle du quota
    await connection.query(`
      SELECT id
      FROM Verrou_administrateurs
      WHERE id = 1
      FOR UPDATE
    `);

    // Vérifier le nombre d'administrateurs actifs
    const [countRows] = await connection.query(`
      SELECT COUNT(*) AS total_actifs
      FROM Utilisateurs
      WHERE role = 'admin'
        AND est_actif = 1
    `);

    const activeAdmins = Number(countRows[0].total_actifs);

    if (activeAdmins >= 5) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(400).json({
        status: 'error',
        message: 'La boutique possède déjà 5 administrateurs actifs. Désactivez-en un avant d’en ajouter un nouveau.'
      });
    }

    // Vérifier si l'email existe déjà
    const [existing] = await connection.query(
      'SELECT id FROM Utilisateurs WHERE email = ?',
      [emailAdmin]
    );

    if (existing.length > 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(409).json({
        status: 'error',
        message: 'Cet email est déjà utilisé.'
      });
    }

    // Hachage sécurisé du mot de passe
    const passwordHash = await bcrypt.hash(password, 10);

    // Insertion du nouvel administrateur
    const [insertResult] = await connection.query(`
      INSERT INTO Utilisateurs
        (nom, email, mot_de_passe_hash, role, est_actif)
      VALUES (?, ?, ?, 'admin', 1)
    `, [nomAdmin, emailAdmin, passwordHash]);

    // Enregistrement dans l'historique des actions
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
        'CREATION_ADMINISTRATEUR',
        'Utilisateurs',
        ?,
        JSON_OBJECT('nom', ?, 'email', ?),
        ?
      )
    `, [
      req.user.id,
      insertResult.insertId,
      nomAdmin,
      emailAdmin,
      req.ip || '127.0.0.1'
    ]);

    await connection.commit();
    transactionStarted = false;

    return res.status(201).json({
      status: 'success',
      message: `Administrateur créé avec succès. (${activeAdmins + 1}/5 places occupées)`,
      admin: {
        id: insertResult.insertId,
        nom: nomAdmin,
        email: emailAdmin,
        role: 'admin',
        est_actif: 1
      }
    });

  } catch (error) {
    if (transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur création administrateur :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la création de l’administrateur.'
    });

  } finally {
    connection.release();
  }
};


// =====================================================
// 3. ACTIVER OU DÉSACTIVER UN ADMINISTRATEUR
// =====================================================

exports.toggleAdminStatus = async (req, res) => {
  const connection = await pool.getConnection();
  let transactionStarted = false;

  try {
    const adminId = Number.parseInt(req.params.id, 10);
    const { est_actif } = req.body;

    // Vérifier l'identifiant
    if (!Number.isInteger(adminId) || adminId <= 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Identifiant administrateur invalide.'
      });
    }

    // Accepter uniquement les nombres 0 ou 1
    if (est_actif !== 0 && est_actif !== 1) {
      return res.status(400).json({
        status: 'error',
        message: 'Le champ est_actif doit être égal à 0 (inactif) ou 1 (actif).'
      });
    }

    // Empêcher un administrateur de se désactiver lui-même
    if (Number(req.user.id) === adminId && est_actif === 0) {
      return res.status(400).json({
        status: 'error',
        message: 'Vous ne pouvez pas désactiver votre propre compte administrateur.'
      });
    }

    await connection.beginTransaction();
    transactionStarted = true;

    // Verrouiller le contrôle du quota
    await connection.query(`
      SELECT id
      FROM Verrou_administrateurs
      WHERE id = 1
      FOR UPDATE
    `);

    // Vérifier que l'administrateur existe
    const [admins] = await connection.query(`
      SELECT id, nom, email, est_actif
      FROM Utilisateurs
      WHERE id = ? AND role = 'admin'
      FOR UPDATE
    `, [adminId]);

    if (admins.length === 0) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(404).json({
        status: 'error',
        message: 'Administrateur introuvable.'
      });
    }

    const ancienStatut = Number(admins[0].est_actif);

    // Éviter une mise à jour inutile
    if (ancienStatut === est_actif) {
      await connection.rollback();
      transactionStarted = false;

      return res.status(200).json({
        status: 'success',
        message: `Cet administrateur est déjà ${est_actif === 1 ? 'actif' : 'désactivé'}.`
      });
    }

    // Si activation, vérifier le quota maximal
    if (est_actif === 1) {
      const [countRows] = await connection.query(`
        SELECT COUNT(*) AS total_actifs
        FROM Utilisateurs
        WHERE role = 'admin'
          AND est_actif = 1
      `);

      if (Number(countRows[0].total_actifs) >= 5) {
        await connection.rollback();
        transactionStarted = false;

        return res.status(400).json({
          status: 'error',
          message: 'Impossible de réactiver cet administrateur : le quota maximal de 5 administrateurs actifs est atteint.'
        });
      }
    }

    // Mise à jour du statut
    await connection.query(`
      UPDATE Utilisateurs
      SET est_actif = ?
      WHERE id = ? AND role = 'admin'
    `, [est_actif, adminId]);

    // Enregistrement de l'action dans l'historique
    await connection.query(`
      INSERT INTO Historiques_actions
        (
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
        ?,
        'Utilisateurs',
        ?,
        JSON_OBJECT('est_actif', ?),
        JSON_OBJECT('est_actif', ?),
        ?
      )
    `, [
      req.user.id,
      est_actif === 1
        ? 'ACTIVATION_ADMIN'
        : 'DESACTIVATION_ADMIN',
      adminId,
      ancienStatut,
      est_actif,
      req.ip || '127.0.0.1'
    ]);

    await connection.commit();
    transactionStarted = false;

    return res.status(200).json({
      status: 'success',
      message: `Statut de l'administrateur mis à jour : ${est_actif === 1 ? 'Actif' : 'Désactivé'}.`
    });

  } catch (error) {
    if (transactionStarted) {
      await connection.rollback();
    }

    console.error('Erreur modification administrateur :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la modification du statut de l’administrateur.'
    });

  } finally {
    connection.release();
  }
};
