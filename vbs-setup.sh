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

# Step 2: Get API Key
echo ""
echo "Step 2: Enter your API Key"
read -r -p "API Key: " API_KEY

if [ -z "$API_KEY" ]; then
    echo "Error: API Key cannot be empty."
    exit 1
fi

# Step 3: Detect available models
echo ""
echo "Step 3: Detecting available models..."
echo ""

# Try to list models via API
MODELS_JSON=$(curl -s -H "Authorization: Bearer $API_KEY" "$API_BASE_URL/models" 2>/dev/null)

if [ -z "$MODELS_JSON" ] || echo "$MODELS_JSON" | python3 -c "import sys,json; d=json.load(sys.stdin); print('no')" 2>/dev/null | grep -q "no"; then
    echo "Could not fetch model list from API. Using pre-defined models."
    AVAILABLE_MODELS='[
        {"id": "gpt-5.5", "name": "GPT-5.5"},
        {"id": "gpt-5.6-luna", "name": "GPT-5.6 Luna"},
        {"id": "gpt-5.6-terra", "name": "GPT-5.6 Terra"},
        {"id": "gpt-5.6-sol", "name": "GPT-5.6 Sol"},
        {"id": "gpt-6-astra", "name": "GPT-6 Astra"}
    ]'
else
    # Extract model list
    AVAILABLE_MODELS=$(echo "$MODELS_JSON" | python3 -c "
import sys, json
data = json.load(sys.stdin)
models = []
if 'data' in data:
    for m in data['data']:
        models.append({'id': m['id'], 'name': m.get('name', m['id'])})
elif isinstance(data, list):
    for m in data:
        models.append({'id': m['id'], 'name': m.get('name', m['id'])})
print(json.dumps(models))
" 2>/dev/null)
    
    if [ -z "$AVAILABLE_MODELS" ] || [ "$AVAILABLE_MODELS" = "[]" ]; then
        echo "Could not fetch model list from API. Using pre-defined models."
        AVAILABLE_MODELS='[
            {"id": "gpt-5.5", "name": "GPT-5.5"},
            {"id": "gpt-5.6-luna", "name": "GPT-5.6 Luna"},
            {"id": "gpt-5.6-terra", "name": "GPT-5.6 Terra"},
            {"id": "gpt-5.6-sol", "name": "GPT-5.6 Sol"},
            {"id": "gpt-6-astra", "name": "GPT-6 Astra"}
        ]'
    fi
fi

# Display available models
echo "Available models:"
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
    SELECTED_MODELS=($(seq 0 $((INDEX - 1))))
else
    IFS=',' read -ra SELECTED_MODELS <<< "$SELECTION"
fi

# Step 4: Update models.json
echo ""
echo "Step 4: Updating models.json..."

python3 << EOF
import json

with open("$MODELS_FILE", "r", encoding="utf-8") as f:
    models = json.load(f)

selected = json.loads("$AVAILABLE_MODELS")
selected_indices = $SELECTED_MODELS

updated = 0
skipped = 0

# Update selected models in models.json
for idx in selected_indices:
    if idx >= len(selected):
        continue
    
    model_id = selected[idx]["id"]
    model_name = selected[idx]["name"]
    
    # Find and update in models.json
    for model in models:
        if model.get("id") == model_id:
            model["url"] = "$API_BASE_URL"
            model["apiKey"] = "$API_KEY"
            print(f"  Updated: {model_name} ({model_id})")
            updated += 1
            break
    else:
        # Model not in models.json, add it
        new_model = {
            "id": model_id,
            "name": model_name,
            "vendor": "Custom",
            "url": "$API_BASE_URL",
            "apiKey": "$API_KEY",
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

with open("$MODELS_FILE", "w", encoding="utf-8") as f:
    json.dump(models, f, indent=2, ensure_ascii=False)

print(f"\nDone! Updated/Added {updated} model(s).")
print(f"Configuration saved to: $MODELS_FILE")
EOF

echo ""
echo "======================================"
echo "  Configuration Complete!"
echo "======================================"
