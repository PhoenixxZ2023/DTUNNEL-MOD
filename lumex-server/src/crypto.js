const fs = require('fs');
const crypto = require('crypto');

function sha256Hex(input) {
  return crypto.createHash('sha256').update(String(input)).digest('hex');
}

function loadPrivateKey(keysDir) {
  const candidates = [
    `${keysDir}/server_reply_key.pem`,
    `${keysDir}/reply_private.pem`,
  ];
  for (const file of candidates) {
    if (fs.existsSync(file)) {
      return fs.readFileSync(file, 'utf8');
    }
  }
  return null;
}

function signPayload(payloadStr, privateKeyPem) {
  if (!privateKeyPem) return '';
  try {
    const sign = crypto.createSign('SHA256');
    sign.update(Buffer.from(String(payloadStr), 'utf8'));
    sign.end();
    return sign.sign(privateKeyPem, 'base64');
  } catch (_) {
    return '';
  }
}

module.exports = { sha256Hex, loadPrivateKey, signPayload };
