
const pool = require('../config/db');

// Consulter l'historique des actions
// Filtrage par action, utilisateur ou période
exports.getActivityLogs = async (req, res) => {
  try {
    const { action, user_id, limit } = req.query;

    let query = `
      SELECT
        h.id,
        h.utilisateur_id AS user_id,
        h.action,
        h.table_concernee,
        h.identifiant_enregistrement,
        h.anciennes_donnees,
        h.nouvelles_donnees,
        h.adresse_ip,
        h.date_action,
        u.nom AS auteur_nom,
        u.email AS auteur_email,
        u.role AS auteur_role
      FROM Historiques_actions h
      LEFT JOIN Utilisateurs u
        ON h.utilisateur_id = u.id
      WHERE 1=1
    `;

    const params = [];

    // Filtrer par type d'action
    if (action && action.trim()) {
      query += ` AND h.action LIKE ?`;
      params.push(`%${action.trim()}%`);
    }

    // Filtrer par utilisateur
    if (user_id) {
      const utilisateurId = Number(user_id);

      if (!Number.isInteger(utilisateurId) || utilisateurId <= 0) {
        return res.status(400).json({
          status: 'error',
          message: 'Identifiant utilisateur invalide.'
        });
      }

      query += ` AND h.utilisateur_id = ?`;
      params.push(utilisateurId);
    }

    // Limiter le nombre de résultats
    const nombreLimite = Number.parseInt(limit, 10);
    const limite = Number.isInteger(nombreLimite)
      ? Math.min(Math.max(nombreLimite, 1), 500)
      : 100;

    query += ` ORDER BY h.date_action DESC LIMIT ?`;
    params.push(limite);

    const [logs] = await pool.query(query, params);

    res.status(200).json({
      status: 'success',
      total: logs.length,
      data: logs
    });

  } catch (error) {
    console.error(
      'Erreur lors de la récupération des historiques :',
      error
    );

    res.status(500).json({
      status: 'error',
      message: 'Erreur lors de la consultation des historiques.'
    });
  }
};
