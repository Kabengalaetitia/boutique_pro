const mysql = require('mysql2/promise');
const dotenv = require('dotenv');

dotenv.config();

// Création du pool de connexions optimisé pour XAMPP MySQL
const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'boutique_pro_db',
  port: process.env.DB_PORT || 3306,
  waitForConnections: true,
  connectionLimit: 10,       // Maximum 10 connexions simultanées ouvertes
  queueLimit: 0,
  charset: 'utf8mb4'
});

// Test immédiat de la connexion au lancement
pool.getConnection()
  .then((conn) => {
    console.log('✅ Base de données MySQL connectée avec succès (XAMPP)');
    conn.release(); // Libère la connexion pour le pool
  })
  .catch((err) => {
    console.error('❌ Erreur critique de connexion MySQL :', err.message);
    console.error('👉 Vérifiez que le module MySQL de XAMPP est bien démarré.');
  });

module.exports = pool;
