const express = require('express');
const router = express.Router();
const adminController = require('../controllers/adminController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

// Toutes les routes de ce fichier sont strictement réservées aux administrateurs connectés
router.use(authMiddleware);
router.use(requireAdmin);

router.get('/', adminController.getAllAdmins);
router.post('/', adminController.createAdmin);
router.patch('/:id/status', adminController.toggleAdminStatus);

module.exports = router;
