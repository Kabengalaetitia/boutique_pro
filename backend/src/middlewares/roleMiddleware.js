// Middleware pour restreindre l'accès à un ou plusieurs rôles spécifiques
exports.requireRole = (...allowedRoles) => {
  return (req, res, next) => {
    if (!req.user || !allowedRoles.includes(req.user.role)) {
      return res.status(403).json({
        status: 'error',
        message: `Accès interdit : Cette opération nécessite le rôle [${allowedRoles.join(' ou ')}].`
      });
    }
    next();
  };
};

// Raccourci pour exiger strictement le rôle administrateur
exports.requireAdmin = exports.requireRole('admin');
