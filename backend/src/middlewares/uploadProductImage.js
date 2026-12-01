const multer = require('multer');
const path = require('path');
const fs = require('fs');
const crypto = require('crypto');

const uploadDirectory = path.join(__dirname, '../../uploads/products');
fs.mkdirSync(uploadDirectory, { recursive: true });

const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, uploadDirectory);
  },
  filename: (req, file, cb) => {
    const extension = path.extname(file.originalname).toLowerCase() || '.jpg';
    const uniqueName = `${Date.now()}-${crypto.randomUUID()}${extension}`;
    cb(null, uniqueName);
  }
});

const fileFilter = (req, file, cb) => {
  // Log de diagnostic pour voir ce qui arrive réellement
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

  const allowedExtensions = ['.jpg', '.jpeg', '.png', '.webp', '.avif', '.jfif'];
  const extension = path.extname(file.originalname).toLowerCase();

  if (
    allowedTypes.includes(file.mimetype) ||
    allowedExtensions.includes(extension) ||
    file.mimetype.startsWith('image/')
  ) {
    cb(null, true);
  } else {
    const error = new Error(`Format rejeté : ${file.mimetype} (${file.originalname})`);
    error.status = 400;
    error.statusCode = 400;
    cb(error);
  }
};

const upload = multer({
  storage,
  fileFilter,
  limits: {
    fileSize: 5 * 1024 * 1024
  }
});

module.exports = upload;
