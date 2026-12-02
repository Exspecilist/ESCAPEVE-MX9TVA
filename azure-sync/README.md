# Vinxa Azure Cloud Sync (Zero-Knowledge E2EE)

Azure Functions v4 serverless backend for **Vinxa** (`POST/GET /api/keys`, `POST/GET /api/sessions`, `GET /api/sessions/{id}/audio-url`, `GET /api/health`).

Azure **never** receives the user's plaintext `MasterKey` or Sync PIN—only the PBKDF2 + AES-GCM wrapped key and AES-GCM encrypted session/audio payloads.

## 1. Local Setup
```bash
cd "/Volumes/Ansh SSD/Vinxa-ios/azure-sync"
npm install
cp local.settings.json.example local.settings.json
# Fill in COSMOS_ENDPOINT, COSMOS_KEY, STORAGE_ACCOUNT_NAME, STORAGE_ACCOUNT_KEY
npm start
```

## 2. Provision Azure Resources (Azure CLI)
```bash
RESOURCE_GROUP="vinxa-rg"
LOCATION="eastus"
STORAGE_ACCOUNT="vinxastorage$RANDOM"
COSMOS_ACCOUNT="vinxacosmos$RANDOM"
FUNC_APP="vinxa-sync-api-$RANDOM"

az group create --name $RESOURCE_GROUP --location $LOCATION

# Storage Account + vinxa-audio container
az storage account create --name $STORAGE_ACCOUNT --resource-group $RESOURCE_GROUP --location $LOCATION --sku Standard_LRS
az storage container create --name vinxa-audio --account-name $STORAGE_ACCOUNT

# Cosmos DB (NoSQL) with /accountId partition key
az cosmosdb create --name $COSMOS_ACCOUNT --resource-group $RESOURCE_GROUP
az cosmosdb sql database create --account-name $COSMOS_ACCOUNT --resource-group $RESOURCE_GROUP --name vinxa
az cosmosdb sql container create --account-name $COSMOS_ACCOUNT --resource-group $RESOURCE_GROUP --database-name vinxa --name sync --partition-key-path "/accountId"

# Function App (Node.js 20)
az functionapp create --resource-group $RESOURCE_GROUP --consumption-plan-location $LOCATION --runtime node --runtime-version 20 --functions-version 4 --name $FUNC_APP --storage-account $STORAGE_ACCOUNT

# Deploy
func azure functionapp publish $FUNC_APP
```
