const express = require('express');
const router = express.Router();
const logController = require('../controllers/logController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

// Accessible uniquement aux administrateurs
router.use(authMiddleware);
router.use(requireAdmin);

router.get('/', logController.getActivityLogs);

module.exports = router;
