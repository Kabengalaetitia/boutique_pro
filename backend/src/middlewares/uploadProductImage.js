
const multer = require('multer');
const path = require('path');

// =====================================================
// VALIDATION DES IMAGES
// =====================================================

const fileFilter = (req, file, cb) => {
  console.log('--- Fichier reçu ---', {
    originalname: file.originalname,
    mimetype: file.mimetype
  });

  const allowedTypes = [
    'image/jpeg',
    'image/jpg',
    'image/pjpeg',
    'image/png',
    'image/webp',
    'image/avif',
    'image/jfif'
  ];

  const allowedExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.avif',
    '.jfif'
  ];

  const extension = path.extname(file.originalname).toLowerCase();

  if (
    allowedTypes.includes(file.mimetype) ||
    allowedExtensions.includes(extension) ||
    file.mimetype.startsWith('image/')
  ) {
    return cb(null, true);
  }

  const error = new Error(
    `Format rejeté : ${file.mimetype} (${file.originalname})`
  );

  error.status = 400;
  error.statusCode = 400;

  return cb(error);
};

// =====================================================
// STOCKAGE TEMPORAIRE EN MÉMOIRE
// =====================================================

const upload = multer({
  storage: multer.memoryStorage(),
  fileFilter,
  limits: {
    fileSize: 5 * 1024 * 1024
  }
});

module.exports = upload;
