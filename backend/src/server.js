const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const dotenv = require('dotenv');
const pool = require('./config/db');
const path = require('path');

// Chargement des variables d'environnement
dotenv.config();

const app = express();
const PORT = process.env.PORT || 5000;

// Configuration du proxy inverse (Render)
app.set('trust proxy', 1);

// ==========================================
// 1. MIDDLEWARES GLOBAUX
// ==========================================
app.use(helmet({
  contentSecurityPolicy: false,
  crossOriginResourcePolicy: { policy: 'cross-origin' }
})); // Permet l'affichage des PDF dans Chrome
// Origines autorisées pour les applications web
const allowedOrigins = (process.env.CORS_ORIGINS || '')
  .split(',')
  .map(origin => origin.trim())
  .filter(Boolean);

const corsOptions = {
  origin: (origin, callback) => {
    // Autoriser les applications natives, PowerShell et les appels sans Origin
    if (!origin) {
      return callback(null, true);
    }

    // Autoriser les origines explicitement configurées
    if (allowedOrigins.includes(origin)) {
      return callback(null, true);
    }

    // En développement uniquement : autoriser Flutter Web en local
    const isLocalhost =
      /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin);

    if (process.env.NODE_ENV !== 'production' && isLocalhost) {
      return callback(null, true);
    }

    return callback(null, false);
  }
};

app.use(cors(corsOptions));

// Limiter la taille des requêtes JSON à 1 Mo
app.use(express.json({ limit: '1mb' }));
// Images des produits accessibles depuis le serveur
app.use(
  '/uploads',
  express.static(path.join(__dirname, '../uploads'))
);
// ==========================================
// 2. DIAGNOSTIC / HEALTH CHECK
// ==========================================
app.get('/api/health', async (req, res) => {
  try {
    const [rows] = await pool.query('SELECT 1 + 1 AS resultat, NOW() AS heure_serveur');
    res.status(200).json({
      status: 'success',
      message: 'API Boutique Pro fonctionnelle',
      db_status: 'Connectée',
      diagnostic: rows[0]
    });
    } catch (error) {
    console.error('Erreur Health Check :', error.message);

    res.status(500).json({
      status: 'error',
      message: 'Erreur de connexion à la base de données'
    });
  }
});

// ==========================================
// 3. ROUTES MODULAIRES
// ==========================================
app.use('/api/auth', require('./routes/authRoutes'));
app.use('/api/admins', require('./routes/adminRoutes'));
app.use('/api/categories', require('./routes/categoryRoutes'));
app.use('/api/products', require('./routes/productRoutes'));
app.use('/api/stock', require('./routes/stockRoutes'));
app.use('/api/sales', require('./routes/saleRoutes'));
app.use('/api/audit', require('./routes/logRoutes'));
app.use('/api/expenses', require('./routes/expenseRoutes'));
app.use('/api/dashboard', require('./routes/dashboardRoutes'));
app.use('/api/reports', require('./routes/reportRoutes'));
//app.use('/api/pdf', require('./routes/pdfRoutes')); // Assurez-vous que ce fichier existe bien dans ./routes/

// ==========================================
// 4. GESTION DES ERREURS (404 & 500)
// ==========================================
app.use((req, res) => {
  res.status(404).json({
    status: 'error',
    message: `La route ${req.originalUrl} n'existe pas sur ce serveur.`
  });
});

app.use((err, req, res, next) => {
  console.error('🔥 Erreur Serveur :', err.stack);
  res.status(500).json({
    status: 'error',
    message: 'Une erreur interne est survenue sur le serveur.'
  });
});

// ==========================================
// 5. DÉMARRAGE DU SERVEUR
// ==========================================
app.listen(PORT, '0.0.0.0', () => {
  console.log(`\n🚀 Serveur Boutique Pro actif sur : http://localhost:${PORT}`);
  console.log(`🌐 Réseau local         : http://localhost:${PORT}/api/health`);
  console.log(`🩺 Health Check         : http://localhost:${PORT}/api/health`);
  console.log(`🔒 Authentification     : http://localhost:${PORT}/api/auth`);
    console.log(`👑 Administrateurs      : http://localhost:${PORT}/api/admins`);
  console.log(`🏷️  Catégories           : http://localhost:${PORT}/api/categories`);
  console.log(`📦 Catalogue Produits   : http://localhost:${PORT}/api/products`);
  console.log(`📊 Mouvements de Stock  : http://localhost:${PORT}/api/stock/movements`);
  console.log(`🚨 Alertes de Stock     : http://localhost:${PORT}/api/stock/alerts`);
  console.log(`🛒 Caisse & Ventes      : http://localhost:${PORT}/api/sales`);
  console.log(`💸 Dépenses             : http://localhost:${PORT}/api/expenses`);
  console.log(`📈 Dashboard            : http://localhost:${PORT}/api/dashboard/summary`);
  //console.log(`📄 Export PDF (Rapport) : http://localhost:${PORT}/api/reports/financial/pdf\n`);//
});
