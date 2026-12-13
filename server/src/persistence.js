'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

function hasApplicationDefaultCredentials() {
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS || process.env.K_SERVICE ||
      process.env.GCE_METADATA_HOST || process.env.GAE_ENV || process.env.FUNCTION_TARGET) return true;
  const configRoot = process.env.CLOUDSDK_CONFIG ||
    (process.platform === 'win32' ? path.join(process.env.APPDATA || os.homedir(), 'gcloud') : path.join(os.homedir(), '.config', 'gcloud'));
  return fs.existsSync(path.join(configRoot, 'application_default_credentials.json'));
}

async function createFirestorePersistence(logger = console) {
  const serviceAccount = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (!serviceAccount && !hasApplicationDefaultCredentials()) {
    logger.info('Firestore persistence disabled (no Firebase credentials detected).');
    return null;
  }
  try {
    const admin = require('firebase-admin');
    if (!admin.apps.length) {
      if (serviceAccount) {
        const credentials = JSON.parse(serviceAccount);
        admin.initializeApp({ credential: admin.credential.cert(credentials) });
      } else {
        admin.initializeApp({ credential: admin.credential.applicationDefault() });
      }
    }
    const firestore = admin.firestore();
    logger.info('Firestore summary persistence enabled.');
    return {
      async saveSummary(summary) {
        const safe = {
          code: summary.code,
          winner: summary.winner,
          round: summary.round,
          endedAt: new Date(summary.endedAt),
          mvp: summary.mvp,
          playerCount: summary.playerCount,
        };
        await firestore.collection('gameSummaries').doc(summary.code).set(safe);
      },
    };
  } catch (error) {
    logger.warn(`Firestore persistence unavailable; continuing in memory only: ${error.message}`);
    return null;
  }
}

module.exports = { createFirestorePersistence };
