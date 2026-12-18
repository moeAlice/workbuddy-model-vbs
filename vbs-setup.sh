#!/bin/bash
# VBS Models Configuration Script - Interactive Mode
# Usage: chmod +x vbs-setup.sh && ./vbs-setup.sh

export PYTHONIOENCODING=utf-8

MODELS_FILE="$HOME/.workbuddy/models.json"

# Check if models.json exists
if [ ! -f "$MODELS_FILE" ]; then
    echo "错误：未找到 models.json：$HOME/.workbuddy/"
    echo "请先确认已经安装 WorkBuddy。"
    exit 1
fi

echo "======================================"
echo "  VBS 模型配置工具"
echo "======================================"
echo ""

# Step 1: Get API Base URL
echo "步骤 1：输入 API 基础地址"
echo "示例：https://www.666-cloud.com/v1"
read -r -p "API 基础地址：" API_BASE_URL

if [ -z "$API_BASE_URL" ]; then
    echo "错误：API 基础地址不能为空。"
    exit 1
fi
API_BASE_URL="${API_BASE_URL%/}"
while [ "${API_BASE_URL%/}" != "$API_BASE_URL" ]; do
    API_BASE_URL="${API_BASE_URL%/}"
done

# Step 2: Get API Key
echo ""
echo "步骤 2：输入 API 密钥"
read -r -s -p "API 密钥：" API_KEY
echo ""

if [ -z "$API_KEY" ]; then
    echo "错误：API 密钥不能为空。"
    exit 1
fi

# Step 3: Detect available models
echo ""
echo "步骤 3：正在探测可用模型..."
echo ""

# Try the entered URL first, then retry with /v1 when needed.
API_CANDIDATES=("$API_BASE_URL")
if [[ ! "$API_BASE_URL" =~ /v1$ ]]; then
    API_CANDIDATES+=("$API_BASE_URL/v1")
fi

AVAILABLE_MODELS=""
USING_FALLBACK=false
for CANDIDATE in "${API_CANDIDATES[@]}"; do
    echo "正在尝试 $CANDIDATE/models ..."
    MODELS_JSON=$(curl -fsS -H "Authorization: Bearer $API_KEY" "$CANDIDATE/models" 2>/dev/null) || continue
    DETECTED_MODELS=$(printf '%s' "$MODELS_JSON" | python3 -c "
import sys, json
data = json.load(sys.stdin)
models = []
if isinstance(data, dict) and isinstance(data.get('data'), list):
    items = data['data']
elif isinstance(data, list):
    items = data
else:
    items = []
for m in items:
    if isinstance(m, dict) and m.get('id'):
        models.append({'id': m['id'], 'name': m.get('name', m['id'])})
print(json.dumps(models))
" 2>/dev/null)
    if [ -n "$DETECTED_MODELS" ] && [ "$DETECTED_MODELS" != "[]" ]; then
        AVAILABLE_MODELS="$DETECTED_MODELS"
        API_BASE_URL="$CANDIDATE"
        MODEL_COUNT=$(printf '%s' "$AVAILABLE_MODELS" | python3 -c "import json,sys; print(len(json.load(sys.stdin)))")
        echo "探测到 $MODEL_COUNT 个模型。将使用 API 基础地址：$API_BASE_URL"
        break
    fi
done

if [ -z "$AVAILABLE_MODELS" ]; then
    USING_FALLBACK=true
    echo "无法从已测试的 API 地址获取模型列表。"
    echo "下面显示的是未经 API 验证的备用模型，不代表当前密钥拥有使用权限。"
    AVAILABLE_MODELS='[
        {"id": "gpt-5.5", "name": "GPT-5.5"},
        {"id": "gpt-5.6-luna", "name": "GPT-5.6 Luna"},
        {"id": "gpt-5.6-terra", "name": "GPT-5.6 Terra"},
        {"id": "gpt-5.6-sol", "name": "GPT-5.6 Sol"},
        {"id": "gpt-6-astra", "name": "GPT-6 Astra"},
        {"id": "gpt-6-luna", "name": "GPT-6 Luna"},
        {"id": "gpt-6-sol", "name": "GPT-6 Sol"},
        {"id": "gpt-6.1-terra", "name": "GPT-6.1 Terra"},
        {"id": "gpt-6.1-sol", "name": "GPT-6.1 Sol"},
        {"id": "gpt-6.2-sol", "name": "GPT-6.2 Sol"},
        {"id": "gpt-6.2-astra", "name": "GPT-6.2 Astra"},
        {"id": "gpt-6.3-astra", "name": "GPT-6.3 Astra"}
    ]'
fi

# Display available models
if [ "$USING_FALLBACK" = true ]; then
    echo "备用模型（未经 API 验证）："
else
    echo "API 返回的可用模型："
fi
echo ""

# Parse models and display with checkboxes
INDEX=0
declare -a SELECTED_MODELS
while IFS= read -r line; do
    MID=$(echo "$line" | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
    MNAME=$(echo "$line" | python3 -c "import sys,json; print(json.load(sys.stdin)['name'])")
    echo "  [$INDEX] $MNAME ($MID)"
    INDEX=$((INDEX + 1))
done < <(echo "$AVAILABLE_MODELS" | python3 -c "
import sys, json
models = json.load(sys.stdin)
for m in models:
    print(json.dumps(m))
")

echo ""
echo "请选择要配置的模型（多个编号用英文逗号分隔，输入 all 或 全部 选择所有模型）："
read -r -p "选择：" SELECTION

if [ "$SELECTION" = "all" ] || [ "$SELECTION" = "全部" ]; then
    for ((i = 0; i < INDEX; i++)); do
        SELECTED_MODELS+=("$i")
    done
else
    IFS=',' read -ra SELECTED_MODELS <<< "$SELECTION"
fi

SELECTED_INDICES_JSON=$(printf '%s\n' "${SELECTED_MODELS[@]}" | python3 -c '
import json, sys
count = int(sys.argv[1])
indices = []
for value in sys.stdin:
    value = value.strip()
    if not value:
        continue
    try:
        index = int(value)
    except ValueError:
        print(f"错误：{value!r} 不是有效的模型编号。", file=sys.stderr)
        sys.exit(1)
    if index < 0 or index >= count:
        print(f"错误：{value!r} 不是有效的模型编号。", file=sys.stderr)
        sys.exit(1)
    if index not in indices:
        indices.append(index)
if not indices:
    print("错误：请至少选择一个模型。", file=sys.stderr)
    sys.exit(1)
print(json.dumps(indices))
' "$INDEX") || exit 1

# Step 4: Update models.json
echo ""
echo "步骤 4：正在更新 models.json..."

VBS_MODELS_FILE="$MODELS_FILE" \
VBS_API_BASE_URL="$API_BASE_URL" \
VBS_API_KEY="$API_KEY" \
VBS_AVAILABLE_MODELS="$AVAILABLE_MODELS" \
VBS_SELECTED_INDICES="$SELECTED_INDICES_JSON" \
python3 << 'PYTHON'
import json
import os
from ipaddress import ip_address
from urllib.parse import urlsplit

def is_local_model(model):
    if isinstance(model.get("local"), bool):
        return model["local"]
    if model.get("modelPath"):
        return True
    try:
        host = urlsplit(model.get("url") or "").hostname
        return host == "localhost" or ip_address(host).is_loopback
    except ValueError:
        return False

models_file = os.environ["VBS_MODELS_FILE"]
api_base_url = os.environ["VBS_API_BASE_URL"]
api_key = os.environ["VBS_API_KEY"]

with open(models_file, "r", encoding="utf-8") as f:
    models = json.load(f)

selected = json.loads(os.environ["VBS_AVAILABLE_MODELS"])
selected_indices = json.loads(os.environ["VBS_SELECTED_INDICES"])

updated = 0
skipped = 0

# Update selected models in models.json
for idx in selected_indices:
    if idx < 0 or idx >= len(selected):
        continue
    
    model_id = selected[idx]["id"]
    model_name = selected[idx]["name"]
    
    matches = [m for m in models if m.get("id") == model_id]
    model = next((m for m in matches if not is_local_model(m)), None)
    if model is not None:
        model["url"] = api_base_url
        model["apiKey"] = api_key
        print(f"  已更新：{model_name} ({model_id})")
        updated += 1
    elif matches:
        print(f"  已跳过本地模型：{model_name} ({model_id})")
        skipped += 1
    else:
        # Model not in models.json, add it
        new_model = {
            "id": model_id,
            "name": model_name,
            "vendor": "Custom",
            "url": api_base_url,
            "apiKey": api_key,
            "supportsToolCall": True,
            "supportsImages": True,
            "supportsReasoning": True,
            "useCustomProtocol": False,
            "reasoning": {
                "defaultEffort": "max",
                "supportedEfforts": ["low", "medium", "high", "xhigh", "max"]
            }
        }
        models.append(new_model)
        print(f"  已添加：{model_name} ({model_id})")
        updated += 1

if updated:
    with open(models_file, "w", encoding="utf-8") as f:
        json.dump(models, f, indent=2, ensure_ascii=False)

print(f"\n完成！共更新或添加 {updated} 个模型，跳过 {skipped} 个本地模型。")
if updated:
    print(f"配置已保存至：{models_file}")
PYTHON

echo ""
echo "======================================"
echo "  配置完成！"
echo "======================================"
