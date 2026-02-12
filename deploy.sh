#!/bin/bash
# 部署 Service Bus Function 到 Azure 云端
# 运行前请先执行: az login

set -e

# ========== 请根据你的 Azure 资源修改以下变量 ==========
RESOURCE_GROUP="rg-toutiao-dev"            # 你的资源组名称（toutiaostorage123 所在组）
LOCATION="eastus"                         # 区域
# Function App 名称需在 Azure 中全局唯一，若冲突请修改
FUNCTION_APP_NAME="lincoln-sb-blob-handler"
STORAGE_ACCOUNT="toutiaostorage123"

# 从 local.settings.json 读取连接字符串（避免在脚本中写死密钥）
echo "读取 local.settings.json..."
SETTINGS_FILE="$(dirname "$0")/local.settings.json"
if [ ! -f "$SETTINGS_FILE" ]; then
  echo "错误: 找不到 local.settings.json"
  exit 1
fi

SERVICE_BUS_CONN=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values']['ServiceBusConnection'])" 2>/dev/null)
TABLE_STORAGE_CONN=$(python3 -c "import json; print(json.load(open('$SETTINGS_FILE'))['Values']['TableStorageConnectionString'])" 2>/dev/null)

if [ -z "$SERVICE_BUS_CONN" ] || [ -z "$TABLE_STORAGE_CONN" ]; then
  echo "错误: local.settings.json 中缺少 ServiceBusConnection 或 TableStorageConnectionString"
  exit 1
fi

echo "=== 部署 Azure Function: $FUNCTION_APP_NAME ==="

# 设置订阅（可选）
# az account set --subscription "你的订阅ID"

# 获取存储账户连接字符串
echo "1. 获取存储账户连接字符串..."
AZURE_WEB_JOBS_STORAGE=$(az storage account show-connection-string -g "$RESOURCE_GROUP" -n "$STORAGE_ACCOUNT" --query connectionString -o tsv 2>/dev/null) || {
  echo "错误: 无法获取存储账户。请确认资源组 '$RESOURCE_GROUP' 和存储账户 '$STORAGE_ACCOUNT' 正确。"
  exit 1
}

# 创建 Function App（若已存在会报错，可跳过此步手动创建）
echo "2. 创建 Function App（若已存在则跳过）..."
az functionapp create \
  --resource-group "$RESOURCE_GROUP" \
  --consumption-plan-location "$LOCATION" \
  --runtime python \
  --runtime-version 3.11 \
  --functions-version 4 \
  --name "$FUNCTION_APP_NAME" \
  --storage-account "$STORAGE_ACCOUNT" \
  --os-type Linux \
  --output none 2>/dev/null || echo "  (Function App 可能已存在，继续...)"

# 配置应用设置
echo "3. 配置连接字符串..."
az functionapp config appsettings set \
  --name "$FUNCTION_APP_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --settings \
    "AzureWebJobsStorage=$AZURE_WEB_JOBS_STORAGE" \
    "ServiceBusConnection=$SERVICE_BUS_CONN" \
    "TableStorageConnectionString=$TABLE_STORAGE_CONN" \
  --output none

# 部署代码
echo "4. 部署代码到 Azure..."
cd "$(dirname "$0")"
func azure functionapp publish "$FUNCTION_APP_NAME" --python

echo ""
echo "=== 部署完成 ==="
echo "Function App: https://$FUNCTION_APP_NAME.azurewebsites.net"
echo "Service Bus trigger 已在云端运行，会自动处理 blob-created-to-servicebus 队列消息。"
