#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SETTINGS_FILE="$SCRIPT_DIR/local.settings.json"

if ! command -v az >/dev/null 2>&1; then
  echo "❌ Azure CLI (az) not found. Install it with: brew install azure-cli"
  exit 1
fi

if ! az account show >/dev/null 2>&1; then
  echo "🔐 Please sign in to Azure..."
  az login
fi

# Read existing values from local.settings.json
COSMOS_ENDPOINT=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values']['COSMOS_ENDPOINT'])")
COSMOS_KEY=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values']['COSMOS_KEY'])")
COSMOS_DATABASE=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values'].get('COSMOS_DATABASE','vinxa'))")
COSMOS_CONTAINER=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values'].get('COSMOS_CONTAINER','sync'))")
STORAGE_ACCOUNT=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values']['STORAGE_ACCOUNT_NAME'])")
STORAGE_KEY=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values']['STORAGE_ACCOUNT_KEY'])")
AUDIO_CONTAINER=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values'].get('AUDIO_CONTAINER','vinxa-audio'))")

# Discover resource group & location of the existing Storage Account
RESOURCE_GROUP=$(az storage account show --name "$STORAGE_ACCOUNT" --query "resourceGroup" -o tsv)
LOCATION=$(az storage account show --name "$STORAGE_ACCOUNT" --query "location" -o tsv)
FUNC_APP="vinxa-sync-api-$RANDOM"

echo "📦 Resource Group: $RESOURCE_GROUP ($LOCATION)"
echo "🔧 Ensuring Microsoft.Web resource provider is registered..."
az provider register --namespace Microsoft.Web --wait >/dev/null

echo "🚀 Creating Azure Function App: $FUNC_APP..."

az functionapp create \
  --resource-group "$RESOURCE_GROUP" \
  --consumption-plan-location "$LOCATION" \
  --runtime node \
  --runtime-version 22 \
  --functions-version 4 \
  --name "$FUNC_APP" \
  --storage-account "$STORAGE_ACCOUNT" \
  --os-type Linux

echo "⚙️ Configuring environment variables & CORS..."
az functionapp config appsettings set \
  --name "$FUNC_APP" \
  --resource-group "$RESOURCE_GROUP" \
  --settings \
    "COSMOS_ENDPOINT=$COSMOS_ENDPOINT" \
    "COSMOS_KEY=$COSMOS_KEY" \
    "COSMOS_DATABASE=$COSMOS_DATABASE" \
    "COSMOS_CONTAINER=$COSMOS_CONTAINER" \
    "STORAGE_ACCOUNT_NAME=$STORAGE_ACCOUNT" \
    "STORAGE_ACCOUNT_KEY=$STORAGE_KEY" \
    "AUDIO_CONTAINER=$AUDIO_CONTAINER" >/dev/null

az functionapp cors add --name "$FUNC_APP" --resource-group "$RESOURCE_GROUP" --allowed-origins "*" >/dev/null || true

echo "📤 Publishing azure-sync Function App..."
cd "$SCRIPT_DIR"
func azure functionapp publish "$FUNC_APP"

echo "🌐 Enabling Static Website & uploading web-dashboard/..."
az storage blob service-properties update \
  --account-name "$STORAGE_ACCOUNT" \
  --account-key "$STORAGE_KEY" \
  --static-website \
  --index-document index.html \
  --404-document index.html >/dev/null

az storage blob upload-batch \
  --account-name "$STORAGE_ACCOUNT" \
  --account-key "$STORAGE_KEY" \
  --destination '$web' \
  --source "$ROOT_DIR/web-dashboard" \
  --overwrite >/dev/null

WEB_URL=$(az storage account show --name "$STORAGE_ACCOUNT" --resource-group "$RESOURCE_GROUP" --query "primaryEndpoints.web" -o tsv)

echo ""
echo "✅ Production Deployment Complete!"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📱 Azure API URL (paste into VinxaApp Settings):"
echo "   https://${FUNC_APP}.azurewebsites.net"
echo ""
echo "💻 Laptop Web Dashboard URL (open anywhere):"
echo "   ${WEB_URL}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
