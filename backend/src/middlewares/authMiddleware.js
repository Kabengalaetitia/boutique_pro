
const jwt = require('jsonwebtoken');
const pool = require('../config/db');

module.exports = async (req, res, next) => {
  try {
    // 1. Vérifier la présence du jeton
    const authHeader = req.headers.authorization;

    if (!authHeader) {
      return res.status(401).json({
        status: 'error',
        message: 'Accès refusé : Aucun jeton d\'authentification fourni.'
      });
    }

    // 2. Vérifier le format Bearer
    const parts = authHeader.split(' ');

    if (
      parts.length !== 2 ||
      parts[0] !== 'Bearer' ||
      !parts[1]
    ) {
      return res.status(401).json({
        status: 'error',
        message: 'Format de jeton invalide. Utilisez Bearer <token>.'
      });
    }

    // 3. Vérifier la signature et l'expiration du JWT
    let decodedUser;

    try {
      decodedUser = jwt.verify(parts[1], process.env.JWT_SECRET);
    } catch (error) {
      return res.status(403).json({
        status: 'error',
        message: 'Jeton expiré ou invalide. Veuillez vous reconnecter.'
      });
    }

    // 4. Vérifier que le compte existe toujours et reste actif
    const [users] = await pool.query(
      `SELECT id, nom, email, role, est_actif
       FROM Utilisateurs
       WHERE id = ?
       LIMIT 1`,
      [decodedUser.id]
    );

    if (users.length === 0 || Number(users[0].est_actif) !== 1) {
      return res.status(403).json({
        status: 'error',
        message: 'Ce compte est introuvable ou désactivé.'
      });
    }

    // 5. Utiliser les informations actuelles de la base de données
    req.user = {
      id: users[0].id,
      nom: users[0].nom,
      email: users[0].email,
      role: users[0].role
    };

    next();

  } catch (error) {
    console.error('Erreur middleware authentification :', error.message);

    return res.status(500).json({
      status: 'error',
      message: 'Erreur interne lors de la vérification de l\'authentification.'
    });
  }
};
