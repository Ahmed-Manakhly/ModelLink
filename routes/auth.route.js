
const router = require("express").Router();
const rateLimit = require("express-rate-limit");
const authController = require('../controller/auth.controller');

const authLimiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 15,
    standardHeaders: true,
    legacyHeaders: false,
    skip: () => process.env.NODE_ENV === 'test',
});

const otpLimiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 10,
    standardHeaders: true,
    legacyHeaders: false,
    skip: () => process.env.NODE_ENV === 'test',
});

// Public auth (marketplace CLIENT / DEVELOPER)
router.post('/login', authLimiter, authController.login);
router.post('/register', authLimiter, authController.uploadUserFiles, authController.register);
router.get('/me', authController.protect, authController.getMe);
// router.post('/logout', authController.protect, authController.logout);
router.get('/refresh-token', authController.protect, authController.refreshToken);

// -------------------
router.post('/create-email-token', otpLimiter, authController.createEmailToken);
router.patch('/reset-password', otpLimiter, authController.resetPassword);
router.post('/verify-email', otpLimiter, authController.verifyEmailToken);

module.exports = router;
