
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const pool = require('../config/db');

// =====================================================
// INSCRIPTION D'UN NOUVEAU CLIENT
// =====================================================

exports.register = async (req, res) => {
  try {
    const { nom, email, password } = req.body;

    // Vérification des champs obligatoires
    if (!nom || !email || !password) {
      return res.status(400).json({
        status: 'error',
        message: 'Les champs nom, email et mot de passe sont obligatoires.'
      });
    }

    if (password.length < 6) {
      return res.status(400).json({
        status: 'error',
        message: 'Le mot de passe doit comporter au moins 6 caractères.'
      });
    }

    const nomUtilisateur = nom.trim();
    const emailUtilisateur = email.toLowerCase().trim();

    // Vérifier si l'adresse email existe déjà
    const [existing] = await pool.query(
      'SELECT id FROM Utilisateurs WHERE email = ?',
      [emailUtilisateur]
    );

    if (existing.length > 0) {
      return res.status(409).json({
        status: 'error',
        message: 'Cet email est déjà associé à un compte.'
      });
    }

    // Hachage sécurisé du mot de passe
    const motDePasseHash = await bcrypt.hash(password, 10);

    // Inscription publique : le rôle est toujours client
    const [result] = await pool.query(
      `INSERT INTO Utilisateurs
       (nom, email, mot_de_passe_hash, role, est_actif)
       VALUES (?, ?, ?, 'client', 1)`,
      [nomUtilisateur, emailUtilisateur, motDePasseHash]
    );

    // Génération du jeton JWT
    const token = jwt.sign(
      {
        id: result.insertId,
        email: emailUtilisateur,
        role: 'client',
        nom: nomUtilisateur
      },
      process.env.JWT_SECRET,
      {
        expiresIn: process.env.JWT_EXPIRES_IN || '24h'
      }
    );

    return res.status(201).json({
      status: 'success',
      message: 'Compte client créé avec succès.',
      token,
      user: {
        id: result.insertId,
        nom: nomUtilisateur,
        email: emailUtilisateur,
        role: 'client'
      }
    });

  } catch (error) {
    console.error('Erreur inscription :', error);

    return res.status(500).json({
      status: 'error',
      message: "Erreur serveur lors de l'inscription."
    });
  }
};


// =====================================================
// CONNEXION D'UN CLIENT OU D'UN ADMINISTRATEUR
// =====================================================

exports.login = async (req, res) => {
  try {
    const { email, password } = req.body;

    // Vérification des champs obligatoires
    if (!email || !password) {
      return res.status(400).json({
        status: 'error',
        message: 'Email et mot de passe requis.'
      });
    }

    const emailUtilisateur = email.toLowerCase().trim();

    // Recherche de l'utilisateur dans la table Utilisateurs
    const [users] = await pool.query(
      'SELECT * FROM Utilisateurs WHERE email = ? LIMIT 1',
      [emailUtilisateur]
    );

    if (users.length === 0) {
      return res.status(401).json({
        status: 'error',
        message: 'Identifiants incorrects (email introuvable).'
      });
    }

    const user = users[0];

    // Vérifier si le compte est actif
    if (!user.est_actif) {
      return res.status(403).json({
        status: 'error',
        message: "Ce compte a été désactivé par l'administration."
      });
    }

    // Comparaison du mot de passe avec son hash
    const isPasswordValid = await bcrypt.compare(
      password,
      user.mot_de_passe_hash
    );

    if (!isPasswordValid) {
      return res.status(401).json({
        status: 'error',
        message: 'Identifiants incorrects (mot de passe invalide).'
      });
    }

    // Génération du jeton JWT
    const token = jwt.sign(
      {
        id: user.id,
        email: user.email,
        role: user.role,
        nom: user.nom
      },
      process.env.JWT_SECRET,
      {
        expiresIn: process.env.JWT_EXPIRES_IN || '24h'
      }
    );

    // Journaliser la connexion si l'utilisateur est administrateur
    if (user.role === 'admin') {
      await pool.query(
        `INSERT INTO Historiques_actions
         (utilisateur_id, action, table_concernee,
          identifiant_enregistrement, adresse_ip)
         VALUES (?, ?, ?, ?, ?)`,
        [
          user.id,
          'CONNEXION_ADMIN',
          'Utilisateurs',
          user.id,
          req.ip || '127.0.0.1'
        ]
      );
    }

    return res.status(200).json({
      status: 'success',
      message: 'Connexion réussie.',
      token,
      user: {
        id: user.id,
        nom: user.nom,
        email: user.email,
        role: user.role
      }
    });

  } catch (error) {
    console.error('Erreur connexion :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur serveur lors de la connexion.'
    });
  }
};


// =====================================================
// RÉCUPÉRATION DU PROFIL DE L'UTILISATEUR CONNECTÉ
// =====================================================

exports.getMe = async (req, res) => {
  try {
    // Récupération du profil dans la table Utilisateurs
    const [rows] = await pool.query(
      `SELECT
         id,
         nom,
         email,
         role,
         est_actif,
         date_creation
       FROM Utilisateurs
       WHERE id = ?`,
      [req.user.id]
    );

    if (rows.length === 0) {
      return res.status(404).json({
        status: 'error',
        message: 'Utilisateur introuvable.'
      });
    }

    return res.status(200).json({
      status: 'success',
      user: rows[0]
    });

  } catch (error) {
    console.error('Erreur récupération profil :', error);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la récupération du profil.'
    });
  }
};
