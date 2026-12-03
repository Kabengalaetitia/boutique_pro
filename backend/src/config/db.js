
const mysql = require('mysql2/promise');
const dotenv = require('dotenv');
const fs = require('fs');
const path = require('path');

dotenv.config();

// =====================================================
// CONFIGURATION MYSQL / TIDB CLOUD
// =====================================================

const dbHost = process.env.DB_HOST || 'localhost';
const dbSsl = (process.env.DB_SSL || 'false').toLowerCase() === 'true';

const dbConfig = {
  host: dbHost,
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'boutique_pro_db',
  port: Number(process.env.DB_PORT || 3306),
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  charset: 'utf8mb4'
};

// =====================================================
// TLS OBLIGATOIRE POUR TIDB EN PRODUCTION
// =====================================================

if (dbSsl) {
  const caBase64 = process.env.DB_SSL_CA_BASE64;

  let caCertificate;

  if (caBase64) {
    caCertificate = Buffer.from(caBase64, 'base64');
  } else {
    const caPath = process.env.DB_SSL_CA_PATH ||
      path.resolve(__dirname, '../../certs/ca.pem');

    if (!fs.existsSync(caPath)) {
      throw new Error(`Certificat CA introuvable : ${caPath}`);
    }

    caCertificate = fs.readFileSync(caPath);
  }

  dbConfig.ssl = {
    ca: caCertificate,
    rejectUnauthorized: true,
    minVersion: 'TLSv1.2'
  };
}
// =====================================================
// CREATION DU POOL
// =====================================================

const pool = mysql.createPool(dbConfig);

// =====================================================
// VERIFICATION DE LA CONNEXION
// =====================================================

pool.getConnection()
  .then((conn) => {
    console.log(
      `✅ Base de données connectée : ${dbHost}:${dbConfig.port}`
    );

    console.log(
      dbSsl
        ? '🔒 Connexion TLS activée avec vérification du certificat.'
        : '🔓 Connexion sans TLS (mode local).'
    );

    conn.release();
  })
  .catch((err) => {
    console.error(
      '❌ Erreur de connexion à la base de données :',
      err.message
    );
  });

module.exports = pool;
