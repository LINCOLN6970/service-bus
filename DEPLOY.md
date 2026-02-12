# 部署到 Azure 云端

## 前置条件

1. 已安装 [Azure CLI](https://learn.microsoft.com/zh-cn/cli/azure/install-azure-cli)
2. 已安装 Azure Functions Core Tools（`func` 命令）
3. 已登录 Azure：`az login`

## 方式一：使用部署脚本（推荐）

1. 编辑 `deploy.sh`，确认以下变量与你的 Azure 资源一致：
   - `RESOURCE_GROUP`：资源组（如 `blob-t`）
   - `LOCATION`：区域（如 `eastus`）
   - `FUNCTION_APP_NAME`：Function App 名称（需全局唯一）
   - `STORAGE_ACCOUNT`：存储账户名称

2. 在终端执行：
   ```bash
   cd "/Users/lincoln/Desktop/Web Development/Service Bus"
   chmod +x deploy.sh
   ./deploy.sh
   ```

## 方式二：手动部署

若 Function App 已存在，只需发布代码：

```bash
func azure functionapp publish <你的FunctionApp名称> --python
```

然后到 Azure Portal → Function App → 配置 → 应用程序设置，添加：
- `ServiceBusConnection`
- `TableStorageConnectionString`

## 方式三：仅发布代码（Function App 已创建且已配置）

```bash
func azure functionapp publish lincoln-sb-blob-handler --python
```

## 部署后

- Service Bus trigger 会在云端持续监听 `blob-created-to-servicebus` 队列
- 上传文件到 Blob 后，Event Grid → Service Bus → 云端 Function 会自动执行
- 无需本地运行 `func start`
