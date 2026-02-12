import os
import json
import uuid
import logging
from datetime import datetime, timezone
from urllib.parse import urlparse

import azure.functions as func
from azure.data.tables import TableServiceClient

app = func.FunctionApp()

# ====== 你要用的表名（沿用你之前的 PosJournalTable）======
TABLE_NAME = "PosJournalTable"

# 环境变量名（你在 Function App -> Environment variables 里要配置）
TABLE_CONN_ENV = "TableStorageConnectionString"
SB_CONN_ENV = "ServiceBusConnection"  # 这个名字必须和 decorator 里的 connection="ServiceBusConnection" 一致


def _get_table_client():
    conn_str = os.getenv(TABLE_CONN_ENV)
    if not conn_str:
        raise ValueError(f"Missing environment variable: {TABLE_CONN_ENV}")

    service = TableServiceClient.from_connection_string(conn_str)
    table = service.get_table_client(TABLE_NAME)

    # 表不存在就创建（存在会抛异常，忽略即可）
    try:
        table.create_table()
    except Exception:
        pass

    return table


def _extract_blob_name_from_event(event: dict) -> str:
    """
    Event Grid 的事件里一般有：
    - event["data"]["url"]：完整 blob URL
    - event["subject"]：/blobServices/default/containers/<container>/blobs/<path>
    """
    data = event.get("data") or {}
    url = data.get("url")
    if url:
        # 例：https://xxx.blob.core.windows.net/incoming/008.xml
        path = urlparse(url).path.lstrip("/")  # incoming/008.xml
        return path

    subject = event.get("subject", "")
    # 例：/blobServices/default/containers/incoming/blobs/008.xml
    marker = "/blobs/"
    if marker in subject:
        return subject.split(marker, 1)[1]  # 008.xml 或者更深层路径

    return ""


@app.service_bus_queue_trigger(
    arg_name="msg",
    queue_name="blob-created-to-servicebus",
    connection=SB_CONN_ENV,
)
def servicebus_handler(msg: func.ServiceBusMessage):
    logging.info("=== ServiceBus message received ===")

    raw = msg.get_body().decode("utf-8")
    logging.info("Raw body: %s", raw)

    # Event Grid -> Service Bus 通常是一个事件数组（list）
    try:
        payload = json.loads(raw)
    except Exception as e:
        logging.exception("JSON parse failed: %s", e)
        return

    events = payload if isinstance(payload, list) else [payload]

    table = _get_table_client()
    now = datetime.now(timezone.utc).isoformat()

    for ev in events:
        blob_name = _extract_blob_name_from_event(ev)
        if not blob_name:
            logging.warning("Cannot extract blob name from event: %s", ev)
            continue

        # 你想写入表的内容（按你的习惯做：PartitionKey/RowKey/时间/BlobName）
        entity = {
            "PartitionKey": "eventgrid",
            "RowKey": str(uuid.uuid4()),
            "TimestampUTC": now,
            "BlobName": blob_name,   # 你要的：记录 blob 名称
            "EventType": ev.get("eventType", ""),
            "Subject": ev.get("subject", ""),
        }

        table.upsert_entity(entity=entity)
        logging.info("Written to %s: BlobName=%s", TABLE_NAME, blob_name)
