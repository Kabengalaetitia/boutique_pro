const express = require('express');
const router = express.Router();
const dashboardController = require('../controllers/dashboardController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

router.use(authMiddleware);
router.use(requireAdmin);

router.get('/summary', dashboardController.getDashboardSummary);
router.get('/top-products', dashboardController.getTopProducts);

module.exports = router;
