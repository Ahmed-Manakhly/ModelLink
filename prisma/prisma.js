const { PrismaClient } = require("@prisma/client");
const logger = require("../utils/logger");

const prisma = new PrismaClient({
    log: [{ emit: 'event', level: 'query' }],
});

prisma.$on('query', (e) => {
    if (e.duration >= 200) {
        logger.warn('Slow Prisma query', { durationMs: e.duration, query: e.query });
    }
});

module.exports = prisma;
