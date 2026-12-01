const express = require('express');
const router = express.Router();
const expenseController = require('../controllers/expenseController');
const authMiddleware = require('../middlewares/authMiddleware');
const { requireAdmin } = require('../middlewares/roleMiddleware');

router.use(authMiddleware);
router.use(requireAdmin);

router.get('/', expenseController.getAllExpenses);
router.post('/', expenseController.createExpense);

module.exports = router;
