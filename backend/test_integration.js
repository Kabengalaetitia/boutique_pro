
/**
 * test_integration.js
 * Tests d'intégration de BOUTIQUE PRO
 * Base de données : boutique_pro_db
 */

const http = require('http');
const https = require('https');

// =====================================================
// CONFIGURATION DES TESTS
// =====================================================

const API_BASE =
  process.env.API_BASE || 'http://localhost:5000/api';

// Identifiants administrateur
const ADMIN_EMAIL = process.env.TEST_ADMIN_EMAIL;
const ADMIN_PASSWORD = process.env.TEST_ADMIN_PASSWORD;

// Identifiants client
const CLIENT_EMAIL = process.env.TEST_CLIENT_EMAIL;
const CLIENT_PASSWORD = process.env.TEST_CLIENT_PASSWORD;

// Mot de passe utilisé uniquement pour le test de quota
const NEW_ADMIN_TEST_PASSWORD =
  process.env.TEST_NEW_ADMIN_PASSWORD;

// Identifiant d'un produit existant
const TEST_PRODUCT_ID = Number(
  process.env.TEST_PRODUCT_ID || 1
);

// Test de création du sixième administrateur
// Désactivé par défaut
const RUN_ADMIN_QUOTA_TEST =
  process.env.RUN_ADMIN_QUOTA_TEST === 'true';

// Délai maximal d'une requête HTTP
const REQUEST_TIMEOUT = 15000;

// =====================================================
// FONCTION DE REQUÊTE HTTP / HTTPS
// =====================================================

function request(method, path, body = null, token = null) {
  return new Promise((resolve, reject) => {
    let url;

    try {
      const baseURL = API_BASE.endsWith('/')
        ? API_BASE
        : `${API_BASE}/`;

      url = new URL(path.replace(/^\/+/, ''), baseURL);
    } catch (error) {
      return reject(
        new Error('URL de l’API invalide.')
      );
    }

    const transport =
      url.protocol === 'https:' ? https :
      url.protocol === 'http:' ? http :
      null;

    if (!transport) {
      return reject(
        new Error('Protocole API non pris en charge.')
      );
    }

    const options = {
      hostname: url.hostname,
      port: url.port || (
        url.protocol === 'https:' ? 443 : 80
      ),
      path: url.pathname + url.search,
      method,
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        ...(token
          ? { Authorization: `Bearer ${token}` }
          : {}),
      },
    };

    const req = transport.request(options, (res) => {
      let data = '';

      res.on('data', (chunk) => {
        data += chunk;
      });

      res.on('end', () => {
        let responseBody = {};

        try {
          responseBody = data ? JSON.parse(data) : {};
        } catch (error) {
          responseBody = {
            message: 'Réponse non JSON reçue du serveur.'
          };
        }

        resolve({
          status: res.statusCode,
          body: responseBody,
        });
      });
    });

    req.setTimeout(REQUEST_TIMEOUT, () => {
      req.destroy(
        new Error('Délai de réponse du serveur dépassé.')
      );
    });

    req.on('error', reject);

    if (body !== null) {
      req.write(JSON.stringify(body));
    }

    req.end();
  });
}

// =====================================================
// RÉCUPÉRATION DU TOKEN
// =====================================================

function extractToken(response) {
  const body = response.body;

  if (!body || typeof body !== 'object') {
    return null;
  }

  return (
    body.token ||
    body.data?.token ||
    body.accessToken ||
    body.data?.accessToken ||
    null
  );
}

// =====================================================
// AFFICHAGE DES RÉSULTATS
// =====================================================

function showResult(number, title, success, detail = '') {
  console.log(
    `TEST ${number} - ${title} : ${
      success ? '✅ SUCCÈS' : '❌ ÉCHEC'
    } ${detail}`
  );
}

function showSkipped(number, title, reason) {
  console.log(
    `TEST ${number} - ${title} : ⏭️ IGNORÉ`
  );

  console.log(`   Motif : ${reason}`);
}

// =====================================================
// TESTS D'INTÉGRATION
// =====================================================

async function runTests() {
  console.log('\n============================================');
  console.log('🧪 TESTS D’INTÉGRATION - BOUTIQUE PRO');
  console.log('============================================');

  console.log(`API : ${API_BASE}\n`);

  let adminToken = null;
  let clientToken = null;

  // ---------------------------------------------------
  // TEST 1 : CONNEXION ADMINISTRATEUR
  // ---------------------------------------------------

  if (!ADMIN_EMAIL || !ADMIN_PASSWORD) {
    showSkipped(
      1,
      'Connexion Administrateur',
      'Définir TEST_ADMIN_EMAIL et TEST_ADMIN_PASSWORD.'
    );
  } else {
    const adminLogin = await request(
      'POST',
      '/auth/login',
      {
        email: ADMIN_EMAIL,
        password: ADMIN_PASSWORD,
      }
    );

    adminToken = extractToken(adminLogin);

    showResult(
      1,
      'Connexion Administrateur',
      adminLogin.status === 200 && !!adminToken,
      `(HTTP ${adminLogin.status})`
    );

    if (!adminToken) {
      console.log(
        '   La connexion administrateur a échoué.'
      );
    }
  }

  // ---------------------------------------------------
  // TEST 2 : CONNEXION CLIENT
  // ---------------------------------------------------

  if (!CLIENT_EMAIL || !CLIENT_PASSWORD) {
    showSkipped(
      2,
      'Connexion Client',
      'Définir TEST_CLIENT_EMAIL et TEST_CLIENT_PASSWORD.'
    );
  } else {
    const clientLogin = await request(
      'POST',
      '/auth/login',
      {
        email: CLIENT_EMAIL,
        password: CLIENT_PASSWORD,
      }
    );

    clientToken = extractToken(clientLogin);

    showResult(
      2,
      'Connexion Client',
      clientLogin.status === 200 && !!clientToken,
      `(HTTP ${clientLogin.status})`
    );

    if (!clientToken) {
      console.log(
        '   La connexion client a échoué.'
      );
    }
  }

  // ---------------------------------------------------
  // TEST 3 : SÉCURITÉ RBAC
  // Un client ne doit pas accéder aux statistiques admin.
  // ---------------------------------------------------

  if (!clientToken) {
    showSkipped(
      3,
      'Blocage des statistiques pour le Client',
      'Une connexion client valide est nécessaire.'
    );
  } else {
    const forbiddenAccess = await request(
      'GET',
      '/dashboard/stats',
      null,
      clientToken
    );

    showResult(
      3,
      'Blocage des statistiques pour le Client',
      forbiddenAccess.status === 403,
      `(HTTP ${forbiddenAccess.status}, attendu : 403)`
    );
  }

  // ---------------------------------------------------
  // TEST 4 : INTÉGRITÉ DU STOCK
  //
  // Une quantité supérieure au stock disponible est
  // envoyée. Le backend doit refuser la vente.
  // Le prix doit être récupéré depuis la base de données.
  // ---------------------------------------------------

  if (!adminToken) {
    showSkipped(
      4,
      'Prévention de la vente avec stock insuffisant',
      'Une connexion administrateur valide est nécessaire.'
    );
  } else if (
    !Number.isInteger(TEST_PRODUCT_ID) ||
    TEST_PRODUCT_ID <= 0
  ) {
    showSkipped(
      4,
      'Prévention de la vente avec stock insuffisant',
      'TEST_PRODUCT_ID doit être un entier positif.'
    );
  } else {
    const overstockSale = await request(
      'POST',
      '/sales',
      {
        articles: [
          {
            produit_id: TEST_PRODUCT_ID,
            quantite: 99999,
          },
        ],
        mode_paiement: 'ESPECES',
        client_id: null,
      },
      adminToken
    );

    const stockRejected =
      overstockSale.status === 400 ||
      overstockSale.status === 409;

    showResult(
      4,
      'Prévention de la vente avec stock insuffisant',
      stockRejected,
      `(HTTP ${overstockSale.status}, attendu : 400 ou 409)`
    );

    if (!stockRejected) {
      console.log(
        '   Attention : la vente n’a pas été refusée comme prévu.'
      );
      console.log(
        '   Vérifie le stock, le produit et la réponse du backend.'
      );
    }
  }

  // ---------------------------------------------------
  // TEST 5 : QUOTA DE 5 ADMINISTRATEURS ACTIFS
  //
  // Ce test est désactivé par défaut.
  // Il nécessite un administrateur connecté et un mot
  // de passe fourni par variable d'environnement.
  // ---------------------------------------------------

  if (!RUN_ADMIN_QUOTA_TEST) {
    showSkipped(
      5,
      'Quota de 5 administrateurs actifs',
      'Activer RUN_ADMIN_QUOTA_TEST=true après vérification de la base.'
    );
  } else if (!adminToken) {
    showSkipped(
      5,
      'Quota de 5 administrateurs actifs',
      'Une connexion administrateur valide est nécessaire.'
    );
  } else if (!NEW_ADMIN_TEST_PASSWORD) {
    showSkipped(
      5,
      'Quota de 5 administrateurs actifs',
      'Définir TEST_NEW_ADMIN_PASSWORD.'
    );
  } else {
    const sixthAdmin = await request(
      'POST',
      '/admins',
      {
        nom: 'Sixième Admin Test',
        email: `admin6_test_${Date.now()}@boutiquepro.local`,
        password: NEW_ADMIN_TEST_PASSWORD,
      },
      adminToken
    );

    const quotaRejected =
      sixthAdmin.status === 400 ||
      sixthAdmin.status === 403 ||
      sixthAdmin.status === 409;

    showResult(
      5,
      'Quota de 5 administrateurs actifs',
      quotaRejected,
      `(HTTP ${sixthAdmin.status})`
    );

    if (!quotaRejected) {
      console.log(
        '   Attention : la création a été acceptée.'
      );

      console.log(
        '   Vérifie le nombre d’administrateurs actifs'
      );

      console.log(
        '   dans la table Utilisateurs.'
      );
    } else {
      console.log(
        '   Motif :',
        sixthAdmin.body?.message || 'Création refusée.'
      );
    }
  }

  // ---------------------------------------------------
  // RÉSUMÉ
  // ---------------------------------------------------

  console.log('\n============================================');
  console.log('🏁 FIN DES TESTS D’INTÉGRATION');
  console.log('============================================\n');
}

// =====================================================
// EXÉCUTION
// =====================================================

runTests().catch((error) => {
  console.error(
    '\n❌ Erreur pendant les tests :',
    error.message
  );

  process.exitCode = 1;
});
