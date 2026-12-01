
const express = require('express');
const router = express.Router();

const { rateLimit } = require('express-rate-limit');

const authController = require('../controllers/authController');
const authMiddleware = require('../middlewares/authMiddleware');

// Protection contre les tentatives répétées de connexion
const loginLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 5,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: {
    status: 'error',
    message: 'Trop de tentatives de connexion. Réessayez dans 15 minutes.'
  }
});

// Protection contre les inscriptions automatisées
const registerLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  limit: 5,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: {
    status: 'error',
    message: 'Trop de tentatives d’inscription. Réessayez dans une heure.'
  }
});

// Routes publiques protégées
router.post('/register', registerLimiter, authController.register);
router.post('/login', loginLimiter, authController.login);

// Route protégée par JWT
router.get('/me', authMiddleware, authController.getMe);

module.exports = router;
