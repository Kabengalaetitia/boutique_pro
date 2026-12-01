const express = require('express');
const router = express.Router();
const categoryController = require('../controllers/categoryController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

// Routes publiques (Accessibles aux clients et visiteurs de la boutique)
router.get('/', categoryController.getAllCategories);
router.get('/:id', categoryController.getCategoryById);

// Routes d'administration (Protégées par JWT et réservées aux Admins)
router.post('/', authMiddleware, requireAdmin, categoryController.createCategory);
router.put('/:id', authMiddleware, requireAdmin, categoryController.updateCategory);
router.delete('/:id', authMiddleware, requireAdmin, categoryController.deleteCategory);

module.exports = router;
