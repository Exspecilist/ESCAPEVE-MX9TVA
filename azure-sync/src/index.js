import { app } from "@azure/functions";
import { CosmosClient } from "@azure/cosmos";
import {
  BlobSASPermissions,
  BlobServiceClient,
  SASProtocol,
  StorageSharedKeyCredential,
  generateBlobSASQueryParameters,
} from "@azure/storage-blob";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

function jsonResponse(status, body) {
  return {
    status,
    headers: {
      "Content-Type": "application/json",
      ...CORS_HEADERS,
    },
    body: JSON.stringify(body),
  };
}

function getCosmosContainer() {
  const endpoint = process.env.COSMOS_ENDPOINT;
  const key = process.env.COSMOS_KEY;
  const dbName = process.env.COSMOS_DATABASE || "vinxa";
  const containerName = process.env.COSMOS_CONTAINER || "sync";
  if (!endpoint || !key) {
    throw new Error("Missing COSMOS_ENDPOINT or COSMOS_KEY environment variables.");
  }
  const client = new CosmosClient({ endpoint, key });
  return client.database(dbName).container(containerName);
}

function createBlobSasUrl(blobPath, permissionsString, ttlMinutes = 15) {
  const accountName = process.env.STORAGE_ACCOUNT_NAME;
  const accountKey = process.env.STORAGE_ACCOUNT_KEY;
  const containerName = process.env.AUDIO_CONTAINER || "vinxa-audio";

  if (!accountName || !accountKey) {
    throw new Error("Missing STORAGE_ACCOUNT_NAME or STORAGE_ACCOUNT_KEY.");
  }

  const credential = new StorageSharedKeyCredential(accountName, accountKey);
  const expiresOn = new Date(Date.now() + ttlMinutes * 60 * 1000);

  const sasToken = generateBlobSASQueryParameters(
    {
      containerName,
      blobName: blobPath,
      permissions: BlobSASPermissions.parse(permissionsString),
      startsOn: new Date(Date.now() - 60 * 1000),
      expiresOn,
      protocol: SASProtocol.HttpsAndHttp,
    },
    credential
  ).toString();

  return `https://${accountName}.blob.core.windows.net/${containerName}/${blobPath}?${sasToken}`;
}

async function ensureAudioContainerExists() {
  const accountName = process.env.STORAGE_ACCOUNT_NAME;
  const accountKey = process.env.STORAGE_ACCOUNT_KEY;
  const containerName = process.env.AUDIO_CONTAINER || "vinxa-audio";
  if (!accountName || !accountKey) return;
  const credential = new StorageSharedKeyCredential(accountName, accountKey);
  const serviceClient = new BlobServiceClient(
    `https://${accountName}.blob.core.windows.net`,
    credential
  );
  await serviceClient.getContainerClient(containerName).createIfNotExists();
}

// MARK: - GET /api/health

app.http("health", {
  methods: ["GET", "OPTIONS"],
  authLevel: "anonymous",
  route: "health",
  handler: async (req) => {
    if (req.method === "OPTIONS") return { status: 204, headers: CORS_HEADERS };
    return jsonResponse(200, { status: "ok", service: "vinxa-azure-sync" });
  },
});

// MARK: - GET/POST /api/keys

app.http("keys", {
  methods: ["GET", "POST", "OPTIONS"],
  authLevel: "anonymous",
  route: "keys",
  handler: async (req) => {
    if (req.method === "OPTIONS") return { status: 204, headers: CORS_HEADERS };

    try {
      const container = getCosmosContainer();

      if (req.method === "POST") {
        const body = await req.json();
        const { accountId, salt, wrappedKey, nonce, tag } = body || {};
        if (!accountId || !salt || !wrappedKey || !nonce || !tag) {
          return jsonResponse(400, { error: "Missing required key bundle fields." });
        }

        const item = {
          id: `key_${accountId}`,
          accountId,
          type: "key",
          salt,
          wrappedKey,
          nonce,
          tag,
          updatedAt: new Date().toISOString(),
        };

        await container.items.upsert(item);
        return jsonResponse(200, { ok: true, accountId });
      }

      // GET /api/keys?accountId=...
      const accountId = req.query.get("accountId");
      if (!accountId) {
        return jsonResponse(400, { error: "Missing accountId query parameter." });
      }

      const { resource } = await container.item(`key_${accountId}`, accountId).read();
      if (!resource) {
        return jsonResponse(404, { error: "Wrapped key not found for accountId." });
      }

      return jsonResponse(200, {
        accountId: resource.accountId,
        salt: resource.salt,
        wrappedKey: resource.wrappedKey,
        nonce: resource.nonce,
        tag: resource.tag,
      });
    } catch (err) {
      return jsonResponse(err.code === 404 ? 404 : 500, {
        error: err.message || "Key operation failed.",
      });
    }
  },
});

// MARK: - GET/POST /api/sessions

app.http("sessions", {
  methods: ["GET", "POST", "OPTIONS"],
  authLevel: "anonymous",
  route: "sessions",
  handler: async (req) => {
    if (req.method === "OPTIONS") return { status: 204, headers: CORS_HEADERS };

    try {
      const container = getCosmosContainer();

      if (req.method === "POST") {
        const body = await req.json();
        const { accountId, sessionId, createdAt, duration, nonce, ciphertext, tag, hasAudio } =
          body || {};

        if (!accountId || !sessionId || !nonce || !ciphertext || !tag) {
          return jsonResponse(400, { error: "Missing required encrypted session fields." });
        }

        const doc = {
          id: sessionId,
          accountId,
          type: "session",
          createdAt: createdAt || new Date().toISOString(),
          duration: Number(duration || 0),
          nonce,
          ciphertext,
          tag,
          hasAudio: Boolean(hasAudio),
          updatedAt: new Date().toISOString(),
        };

        await container.items.upsert(doc);

        let audioUploadUrl = null;
        if (hasAudio) {
          await ensureAudioContainerExists();
          audioUploadUrl = createBlobSasUrl(`${accountId}/${sessionId}.enc`, "cw", 15);
        }

        return jsonResponse(200, {
          ok: true,
          sessionId,
          audioUploadUrl,
        });
      }

      // GET /api/sessions?accountId=...
      const accountId = req.query.get("accountId");
      if (!accountId) {
        return jsonResponse(400, { error: "Missing accountId query parameter." });
      }

      const querySpec = {
        query:
          "SELECT c.id, c.accountId, c.createdAt, c.duration, c.nonce, c.ciphertext, c.tag, c.hasAudio FROM c WHERE c.accountId = @accountId AND c.type = 'session' ORDER BY c.createdAt DESC",
        parameters: [{ name: "@accountId", value: accountId }],
      };

      const { resources } = await container.items.query(querySpec).fetchAll();
      return jsonResponse(200, { sessions: resources });
    } catch (err) {
      return jsonResponse(500, { error: err.message || "Session sync failed." });
    }
  },
});

// MARK: - GET /api/sessions/{id}/audio-url

app.http("sessionAudioUrl", {
  methods: ["GET", "OPTIONS"],
  authLevel: "anonymous",
  route: "sessions/{id}/audio-url",
  handler: async (req) => {
    if (req.method === "OPTIONS") return { status: 204, headers: CORS_HEADERS };

    try {
      const sessionId = req.params.id;
      const accountId = req.query.get("accountId");
      if (!sessionId || !accountId) {
        return jsonResponse(400, { error: "Missing session id or accountId." });
      }

      const audioReadUrl = createBlobSasUrl(`${accountId}/${sessionId}.enc`, "r", 15);
      return jsonResponse(200, { audioReadUrl });
    } catch (err) {
      return jsonResponse(500, { error: err.message || "Failed to generate audio SAS URL." });
    }
  },
});

// MARK: - DELETE /api/sessions/{id}

app.http("sessionDelete", {
  methods: ["DELETE", "OPTIONS"],
  authLevel: "anonymous",
  route: "sessions/{id}",
  handler: async (req) => {
    if (req.method === "OPTIONS") return { status: 204, headers: CORS_HEADERS };

    try {
      const sessionId = req.params.id;
      const accountId = req.query.get("accountId");
      if (!sessionId || !accountId) {
        return jsonResponse(400, { error: "Missing session id or accountId." });
      }

      const container = getCosmosContainer();
      try {
        await container.item(sessionId, accountId).delete();
      } catch (err) {
        if (err.code !== 404) throw err;
      }

      const accountName = process.env.STORAGE_ACCOUNT_NAME;
      const accountKey = process.env.STORAGE_ACCOUNT_KEY;
      const containerName = process.env.AUDIO_CONTAINER || "vinxa-audio";
      if (accountName && accountKey) {
        const credential = new StorageSharedKeyCredential(accountName, accountKey);
        const serviceClient = new BlobServiceClient(
          `https://${accountName}.blob.core.windows.net`,
          credential
        );
        await serviceClient
          .getContainerClient(containerName)
          .getBlockBlobClient(`${accountId}/${sessionId}.enc`)
          .deleteIfExists();
      }

      return jsonResponse(200, { ok: true, deleted: sessionId });
    } catch (err) {
      return jsonResponse(500, { error: err.message || "Failed to delete session." });
    }
  },
});
