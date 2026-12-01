const express = require('express');
const router = express.Router();
const productController = require('../controllers/productController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');
const uploadProductImage = require('../middlewares/uploadProductImage');

// Routes publiques (Accessibles à tous avec masquage automatique des prix d'achat)
router.get('/', productController.getAllProducts);
router.get('/:id', productController.getProductById);

// Routes d'administration (Réservées aux admins authentifiés)
router.post(
  '/upload-image',
  authMiddleware,
  requireAdmin,
  uploadProductImage.single('image'),
  productController.uploadProductImage
);
router.post('/', authMiddleware, requireAdmin, productController.createProduct);
router.put('/:id', authMiddleware, requireAdmin, productController.updateProduct);
router.delete('/:id', authMiddleware, requireAdmin, productController.deleteProduct);

module.exports = router;
