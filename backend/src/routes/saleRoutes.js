const express = require('express');
const router = express.Router();
const saleController = require('../controllers/saleController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

// Toutes les opérations de vente nécessitent d'être connecté (Client ou Admin)
router.use(authMiddleware);

// Espace Client personnel
router.get('/my-purchases', saleController.getMyPurchases);

// Enregistrement d'une vente (Caisse admin ou panier client)
router.post('/', saleController.createSale);

// Consultation d'une facture spécifique (Client propriétaire ou Admin)
router.get('/:id', saleController.getSaleById);

// Routes réservées strictement aux Administrateurs
router.get('/', requireAdmin, saleController.getAllSales);
router.post('/:id/cancel', requireAdmin, saleController.cancelSale);

module.exports = router;
