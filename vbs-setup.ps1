# VBS Models Configuration Script - Interactive Mode (PowerShell)
# Usage: .\vbs-setup.ps1

$ErrorActionPreference = "Stop"
$ModelsFile = "$HOME\.workbuddy\models.json"

# Check if models.json exists
if (-not (Test-Path $ModelsFile)) {
    Write-Host "Error: models.json not found at $HOME\.workbuddy\" -ForegroundColor Red
    Write-Host "Please ensure WorkBuddy is installed first." -ForegroundColor Red
    exit 1
}

Write-Host "======================================" -ForegroundColor Cyan
Write-Host "  VBS Model Configuration Tool" -ForegroundColor Cyan
Write-Host "======================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Get API Base URL
Write-Host "Step 1: Enter your API Base URL" -ForegroundColor Yellow
Write-Host "Example: https://www.666-cloud.com/v1" -ForegroundColor Gray
$APIBaseURL = Read-Host "API Base URL"

if ([string]::IsNullOrWhiteSpace($APIBaseURL)) {
    Write-Host "Error: API Base URL cannot be empty." -ForegroundColor Red
    exit 1
}
$APIBaseURL = $APIBaseURL.Trim().TrimEnd('/')

# Step 2: Get API Key
Write-Host ""
Write-Host "Step 2: Enter your API Key" -ForegroundColor Yellow
$SecureAPIKey = Read-Host "API Key" -AsSecureString
$APIKey = [System.Net.NetworkCredential]::new('', $SecureAPIKey).Password

if ([string]::IsNullOrWhiteSpace($APIKey)) {
    Write-Host "Error: API Key cannot be empty." -ForegroundColor Red
    exit 1
}

# Step 3: Detect available models
Write-Host ""
Write-Host "Step 3: Detecting available models..." -ForegroundColor Yellow
Write-Host ""

function Get-AvailableModels {
    param(
        [string]$BaseURL,
        [string]$Key
    )

    try {
        $Response = Invoke-WebRequest -Uri "$BaseURL/models" -Headers @{"Authorization" = "Bearer $Key"} -UseBasicParsing -TimeoutSec 15
        $Parsed = $Response.Content | ConvertFrom-Json

        if ($null -ne $Parsed.data) {
            $ModelItems = @($Parsed.data)
        } elseif ($Parsed -is [array]) {
            $ModelItems = @($Parsed)
        } else {
            $ModelItems = @()
        }

        $Models = @()
        foreach ($m in $ModelItems) {
            if ($m.id) {
                $Models += @{ id = [string]$m.id; name = if ($m.name) { [string]$m.name } else { [string]$m.id } }
            }
        }

        return @($Models)
    } catch {
        return @()
    }
}

$APICandidates = @($APIBaseURL)
if ($APIBaseURL -notmatch '(?i)/v1$') {
    $APICandidates += "$APIBaseURL/v1"
}

$AvailableModels = @()
$UsingFallback = $false
foreach ($Candidate in $APICandidates) {
    Write-Host "Trying $Candidate/models ..." -ForegroundColor Gray
    $DetectedModels = @(Get-AvailableModels -BaseURL $Candidate -Key $APIKey)
    if ($DetectedModels.Count -gt 0) {
        $AvailableModels = $DetectedModels
        $APIBaseURL = $Candidate
        Write-Host "Detected $($AvailableModels.Count) model(s). Using API Base URL: $APIBaseURL" -ForegroundColor Green
        break
    }
}

# Fallback to pre-defined models if detection failed
if (-not $AvailableModels) {
    $UsingFallback = $true
    Write-Host "Could not fetch a model list from the tested API URLs." -ForegroundColor Yellow
    Write-Host "Showing unverified fallback models; this does not confirm that your key can use them." -ForegroundColor Yellow
    $AvailableModels = @(
        @{ id = "gpt-5.5"; name = "GPT-5.5" },
        @{ id = "gpt-5.6-luna"; name = "GPT-5.6 Luna" },
        @{ id = "gpt-5.6-terra"; name = "GPT-5.6 Terra" },
        @{ id = "gpt-5.6-sol"; name = "GPT-5.6 Sol" },
        @{ id = "gpt-6-astra"; name = "GPT-6 Astra" }
    )
}

# Display available models
if ($UsingFallback) {
    Write-Host "Fallback models (not verified by the API):" -ForegroundColor White
} else {
    Write-Host "Available models returned by the API:" -ForegroundColor White
}
Write-Host ""

for ($i = 0; $i -lt $AvailableModels.Count; $i++) {
    Write-Host "  [$($i)] $($AvailableModels[$i].name) ($($AvailableModels[$i].id))" -ForegroundColor White
}

Write-Host ""
Write-Host "Select models to configure (enter indices separated by comma, or 'all' for all):" -ForegroundColor Yellow
$Selection = Read-Host "Selection"

$SelectedIndices = @()
if ($Selection.ToLower() -eq "all") {
    $SelectedIndices = @(0..($AvailableModels.Count - 1))
} else {
    foreach ($Item in ($Selection -split ',')) {
        $ParsedIndex = 0
        $IsValidIndex = [int]::TryParse($Item.Trim(), [ref]$ParsedIndex)
        if (-not $IsValidIndex -or $ParsedIndex -lt 0 -or $ParsedIndex -ge $AvailableModels.Count) {
            Write-Host "Error: '$($Item.Trim())' is not a valid model index." -ForegroundColor Red
            exit 1
        }
        if ($SelectedIndices -notcontains $ParsedIndex) {
            $SelectedIndices += $ParsedIndex
        }
    }
}

if ($SelectedIndices.Count -eq 0) {
    Write-Host "Error: select at least one model." -ForegroundColor Red
    exit 1
}

function Find-PythonCommand {
    foreach ($CommandName in @('python3', 'python', 'py')) {
        if (-not (Get-Command $CommandName -ErrorAction SilentlyContinue)) {
            continue
        }

        $VersionOutput = & $CommandName --version 2>&1
        if ($? -and $VersionOutput -match '^Python \d') {
            return $CommandName
        }
    }

    return $null
}

$PythonCommand = Find-PythonCommand
if (-not $PythonCommand) {
    Write-Host "Error: Python 3 is required but no working python3, python, or py command was found." -ForegroundColor Red
    exit 1
}

# Step 4: Update models.json
Write-Host ""
Write-Host "Step 4: Updating models.json..." -ForegroundColor Yellow

# Preserve the complete model list so selected indices always point to the displayed models.
$AvailableModelsJSON = ConvertTo-Json -InputObject @($AvailableModels) -Compress
$SelectedIndicesJSON = ConvertTo-Json -InputObject @($SelectedIndices) -Compress

& $PythonCommand -c "
import json
import sys

models_file = sys.argv[1]
api_base_url = sys.argv[2]
api_key = sys.argv[3]
available_models = json.loads(sys.argv[4])
selected_indices = json.loads(sys.argv[5])

with open(models_file, 'r', encoding='utf-8') as f:
    models = json.load(f)

updated = 0

# Update selected models in models.json
for idx in selected_indices:
    if idx < 0 or idx >= len(available_models):
        continue
    
    model_id = available_models[idx]['id']
    model_name = available_models[idx]['name']
    
    # Find and update in models.json
    found = False
    for model in models:
        if model.get('id') == model_id:
            model['url'] = api_base_url
            model['apiKey'] = api_key
            print(f'  Updated: {model_name} ({model_id})')
            updated += 1
            found = True
            break
    
    if not found:
        # Model not in models.json, add it
        new_model = {
            'id': model_id,
            'name': model_name,
            'vendor': 'Custom',
            'url': api_base_url,
            'apiKey': api_key,
            'supportsToolCall': True,
            'supportsImages': True,
            'supportsReasoning': True,
            'useCustomProtocol': False,
            'reasoning': {
                'defaultEffort': 'max',
                'supportedEfforts': ['low', 'medium', 'high', 'xhigh', 'max']
            }
        }
        models.append(new_model)
        print(f'  Added: {model_name} ({model_id})')
        updated += 1

with open(models_file, 'w', encoding='utf-8') as f:
    json.dump(models, f, indent=2, ensure_ascii=False)

print(f'\nDone! Updated/Added {updated} model(s).')
print(f'Configuration saved to: {models_file}')
" "$ModelsFile" "$APIBaseURL" "$APIKey" "$AvailableModelsJSON" "$SelectedIndicesJSON"

if (-not $?) {
    Write-Host "Error: failed to update models.json." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "======================================" -ForegroundColor Green
Write-Host "  Configuration Complete!" -ForegroundColor Green
Write-Host "======================================" -ForegroundColor Green
