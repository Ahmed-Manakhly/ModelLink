const path = require("path");
const fs = require("fs");
const createError = require("./createError");

/**
 * Safely deliver a decrypted asset value as a local file download,
 * a validated external HTTP(S) redirect, or a JSON payload.
 */
function sendAssetDownloadResponse(res, next, asset, decryptedValue) {
    if (asset.type === "DOWNLOAD_LINK" || asset.type === "API_ENDPOINT") {
        const publicDir = process.env.PUBLIC_DIR;

        if (publicDir) {
            const baseDir = path.resolve(publicDir);
            const resolved = path.resolve(baseDir, decryptedValue);
            if (!resolved.startsWith(baseDir + path.sep)) {
                return next(new createError(403, "Invalid asset path."));
            }
            if (fs.existsSync(resolved) && fs.lstatSync(resolved).isFile()) {
                return res.download(resolved);
            }
        }

        if (!/^https?:\/\//i.test(decryptedValue)) {
            return next(new createError(400, "Invalid external asset URL."));
        }

        return res.redirect(decryptedValue);
    }

    return res.status(200).json({
        status: "success",
        type: asset.type,
        value: decryptedValue
    });
}

module.exports = { sendAssetDownloadResponse };
