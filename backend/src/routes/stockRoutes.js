const express = require('express');
const router = express.Router();
const stockController = require('../controllers/stockController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

// Toutes les opérations de gestion de stock exigent d'être un Administrateur authentifié
router.use(authMiddleware);
router.use(requireAdmin);

router.get('/movements', stockController.getAllMovements);
router.post('/entries', stockController.createStockEntry);
router.post('/exits', stockController.createStockExit);
router.get('/alerts', stockController.getStockAlerts);

module.exports = router;
