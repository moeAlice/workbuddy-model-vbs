#!/bin/bash
# VBS Models Configuration Script - Interactive Mode
# Usage: chmod +x vbs-setup.sh && ./vbs-setup.sh

MODELS_FILE="$HOME/.workbuddy/models.json"

# Check if models.json exists
if [ ! -f "$MODELS_FILE" ]; then
    echo "Error: models.json not found at $HOME/.workbuddy/"
    echo "Please ensure WorkBuddy is installed first."
    exit 1
fi

echo "======================================"
echo "  VBS Model Configuration Tool"
echo "======================================"
echo ""

# Step 1: Get API Base URL
echo "Step 1: Enter your API Base URL"
echo "Example: https://www.666-cloud.com/v1"
read -r -p "API Base URL: " API_BASE_URL

if [ -z "$API_BASE_URL" ]; then
    echo "Error: API Base URL cannot be empty."
    exit 1
fi
API_BASE_URL="${API_BASE_URL%/}"
while [ "${API_BASE_URL%/}" != "$API_BASE_URL" ]; do
    API_BASE_URL="${API_BASE_URL%/}"
done

# Step 2: Get API Key
echo ""
echo "Step 2: Enter your API Key"
read -r -s -p "API Key: " API_KEY
echo ""

if [ -z "$API_KEY" ]; then
    echo "Error: API Key cannot be empty."
    exit 1
fi

# Step 3: Detect available models
echo ""
echo "Step 3: Detecting available models..."
echo ""

# Try the entered URL first, then retry with /v1 when needed.
API_CANDIDATES=("$API_BASE_URL")
if [[ ! "$API_BASE_URL" =~ /v1$ ]]; then
    API_CANDIDATES+=("$API_BASE_URL/v1")
fi

AVAILABLE_MODELS=""
USING_FALLBACK=false
for CANDIDATE in "${API_CANDIDATES[@]}"; do
    echo "Trying $CANDIDATE/models ..."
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
        echo "Detected $MODEL_COUNT model(s). Using API Base URL: $API_BASE_URL"
        break
    fi
done

if [ -z "$AVAILABLE_MODELS" ]; then
    USING_FALLBACK=true
    echo "Could not fetch a model list from the tested API URLs."
    echo "Showing unverified fallback models; this does not confirm that your key can use them."
    AVAILABLE_MODELS='[
        {"id": "gpt-5.5", "name": "GPT-5.5"},
        {"id": "gpt-5.6-luna", "name": "GPT-5.6 Luna"},
        {"id": "gpt-5.6-terra", "name": "GPT-5.6 Terra"},
        {"id": "gpt-5.6-sol", "name": "GPT-5.6 Sol"},
        {"id": "gpt-6-astra", "name": "GPT-6 Astra"}
    ]'
fi

# Display available models
if [ "$USING_FALLBACK" = true ]; then
    echo "Fallback models (not verified by the API):"
else
    echo "Available models returned by the API:"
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
echo "Select models to configure (enter indices separated by comma, or 'all' for all):"
read -r -p "Selection: " SELECTION

if [ "$SELECTION" = "all" ]; then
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
        print(f"Error: {value!r} is not a valid model index.", file=sys.stderr)
        sys.exit(1)
    if index < 0 or index >= count:
        print(f"Error: {value!r} is not a valid model index.", file=sys.stderr)
        sys.exit(1)
    if index not in indices:
        indices.append(index)
if not indices:
    print("Error: select at least one model.", file=sys.stderr)
    sys.exit(1)
print(json.dumps(indices))
' "$INDEX") || exit 1

# Step 4: Update models.json
echo ""
echo "Step 4: Updating models.json..."

VBS_MODELS_FILE="$MODELS_FILE" \
VBS_API_BASE_URL="$API_BASE_URL" \
VBS_API_KEY="$API_KEY" \
VBS_AVAILABLE_MODELS="$AVAILABLE_MODELS" \
VBS_SELECTED_INDICES="$SELECTED_INDICES_JSON" \
python3 << 'PYTHON'
import json
import os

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
    
    # Find and update in models.json
    for model in models:
        if model.get("id") == model_id:
            model["url"] = api_base_url
            model["apiKey"] = api_key
            print(f"  Updated: {model_name} ({model_id})")
            updated += 1
            break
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
        print(f"  Added: {model_name} ({model_id})")
        updated += 1

with open(models_file, "w", encoding="utf-8") as f:
    json.dump(models, f, indent=2, ensure_ascii=False)

print(f"\nDone! Updated/Added {updated} model(s).")
print(f"Configuration saved to: {models_file}")
PYTHON

echo ""
echo "======================================"
echo "  Configuration Complete!"
echo "======================================"
