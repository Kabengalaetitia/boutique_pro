const express = require('express');
const router = express.Router();
const reportController = require('../controllers/reportController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

// Bilan global PDF (Réservé à l'administrateur)
router.get('/financial/pdf', authMiddleware, requireAdmin, reportController.getFinancialReportPDF);

// Reçu de vente PDF (Accessible à l'admin et au client authentifié)
router.get('/receipt/:id/pdf', authMiddleware, reportController.getInvoiceReceiptPDF);

module.exports = router;
