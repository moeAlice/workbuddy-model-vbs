# VBS Models Configuration Script - Interactive Mode (PowerShell)
# Usage: .\vbs-setup.ps1

$ErrorActionPreference = "Stop"
$ModelsFile = "$HOME\.workbuddy\models.json"

# Check if models.json exists
if (-not (Test-Path $ModelsFile)) {
    Write-Host "错误：未找到 models.json：$HOME\.workbuddy\" -ForegroundColor Red
    Write-Host "请先确认已经安装 WorkBuddy。" -ForegroundColor Red
    exit 1
}

Write-Host "======================================" -ForegroundColor Cyan
Write-Host "  VBS 模型配置工具" -ForegroundColor Cyan
Write-Host "======================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Get API Base URL
Write-Host "步骤 1：输入 API 基础地址" -ForegroundColor Yellow
Write-Host "示例：https://www.666-cloud.com/v1" -ForegroundColor Gray
$APIBaseURL = Read-Host "API 基础地址"

if ([string]::IsNullOrWhiteSpace($APIBaseURL)) {
    Write-Host "错误：API 基础地址不能为空。" -ForegroundColor Red
    exit 1
}
$APIBaseURL = $APIBaseURL.Trim().TrimEnd('/')

# Step 2: Get API Key
Write-Host ""
Write-Host "步骤 2：输入 API 密钥" -ForegroundColor Yellow
$SecureAPIKey = Read-Host "API 密钥" -AsSecureString
$APIKey = [System.Net.NetworkCredential]::new('', $SecureAPIKey).Password

if ([string]::IsNullOrWhiteSpace($APIKey)) {
    Write-Host "错误：API 密钥不能为空。" -ForegroundColor Red
    exit 1
}

# Step 3: Detect available models
Write-Host ""
Write-Host "步骤 3：正在探测可用模型..." -ForegroundColor Yellow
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
    Write-Host "正在尝试 $Candidate/models ..." -ForegroundColor Gray
    $DetectedModels = @(Get-AvailableModels -BaseURL $Candidate -Key $APIKey)
    if ($DetectedModels.Count -gt 0) {
        $AvailableModels = $DetectedModels
        $APIBaseURL = $Candidate
        Write-Host "探测到 $($AvailableModels.Count) 个模型。将使用 API 基础地址：$APIBaseURL" -ForegroundColor Green
        break
    }
}

# Fallback to pre-defined models if detection failed
if (-not $AvailableModels) {
    $UsingFallback = $true
    Write-Host "无法从已测试的 API 地址获取模型列表。" -ForegroundColor Yellow
    Write-Host "下面显示的是未经 API 验证的备用模型，不代表当前密钥拥有使用权限。" -ForegroundColor Yellow
    $AvailableModels = @(
        @{ id = "gpt-5.5"; name = "GPT-5.5" },
        @{ id = "gpt-5.6-luna"; name = "GPT-5.6 Luna" },
        @{ id = "gpt-5.6-terra"; name = "GPT-5.6 Terra" },
        @{ id = "gpt-5.6-sol"; name = "GPT-5.6 Sol" },
        @{ id = "gpt-6-astra"; name = "GPT-6 Astra" },
        @{ id = "gpt-6-luna"; name = "GPT-6 Luna" },
        @{ id = "gpt-6-sol"; name = "GPT-6 Sol" },
        @{ id = "gpt-6.1-terra"; name = "GPT-6.1 Terra" },
        @{ id = "gpt-6.1-sol"; name = "GPT-6.1 Sol" },
        @{ id = "gpt-6.2-sol"; name = "GPT-6.2 Sol" },
        @{ id = "gpt-6.2-astra"; name = "GPT-6.2 Astra" },
        @{ id = "gpt-6.3-astra"; name = "GPT-6.3 Astra" }
    )
}

# Display available models
if ($UsingFallback) {
    Write-Host "备用模型（未经 API 验证）：" -ForegroundColor White
} else {
    Write-Host "API 返回的可用模型：" -ForegroundColor White
}
Write-Host ""

for ($i = 0; $i -lt $AvailableModels.Count; $i++) {
    Write-Host "  [$($i)] $($AvailableModels[$i].name) ($($AvailableModels[$i].id))" -ForegroundColor White
}

Write-Host ""
Write-Host "请选择要配置的模型（多个编号用英文逗号分隔，输入 all 或 全部 选择所有模型）：" -ForegroundColor Yellow
$Selection = Read-Host "选择"

$SelectedIndices = @()
if ($Selection.ToLower() -eq "all" -or $Selection -eq "全部") {
    $SelectedIndices = @(0..($AvailableModels.Count - 1))
} else {
    foreach ($Item in ($Selection -split ',')) {
        $ParsedIndex = 0
        $IsValidIndex = [int]::TryParse($Item.Trim(), [ref]$ParsedIndex)
        if (-not $IsValidIndex -or $ParsedIndex -lt 0 -or $ParsedIndex -ge $AvailableModels.Count) {
            Write-Host "错误：'$($Item.Trim())' 不是有效的模型编号。" -ForegroundColor Red
            exit 1
        }
        if ($SelectedIndices -notcontains $ParsedIndex) {
            $SelectedIndices += $ParsedIndex
        }
    }
}

if ($SelectedIndices.Count -eq 0) {
    Write-Host "错误：请至少选择一个模型。" -ForegroundColor Red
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
    Write-Host "错误：需要 Python 3，但未找到可用的 python3、python 或 py 命令。" -ForegroundColor Red
    exit 1
}

# Step 4: Update models.json
Write-Host ""
Write-Host "步骤 4：正在更新 models.json..." -ForegroundColor Yellow

# Preserve the complete model list so selected indices always point to the displayed models.
$AvailableModelsJSON = ConvertTo-Json -InputObject @($AvailableModels) -Compress
$SelectedIndicesJSON = ConvertTo-Json -InputObject @($SelectedIndices) -Compress

$EnvironmentValues = @{
    WORKBUDDY_VBS_SETUP_MODELS_FILE = $ModelsFile
    WORKBUDDY_VBS_SETUP_API_BASE_URL = $APIBaseURL
    WORKBUDDY_VBS_SETUP_API_KEY = $APIKey
    WORKBUDDY_VBS_SETUP_AVAILABLE_MODELS = $AvailableModelsJSON
    WORKBUDDY_VBS_SETUP_SELECTED_INDICES = $SelectedIndicesJSON
}
$PreviousEnvironmentValues = @{}
foreach ($Name in $EnvironmentValues.Keys) {
    $PreviousEnvironmentValues[$Name] = [Environment]::GetEnvironmentVariable($Name, 'Process')
    [Environment]::SetEnvironmentVariable($Name, $EnvironmentValues[$Name], 'Process')
}

$UpdateSucceeded = $false
try {
    & $PythonCommand -c "
import json
import os
from ipaddress import ip_address
from urllib.parse import urlsplit

def is_local_model(model):
    if isinstance(model.get('local'), bool):
        return model['local']
    if model.get('modelPath'):
        return True
    try:
        host = urlsplit(model.get('url') or '').hostname
        return host == 'localhost' or ip_address(host).is_loopback
    except ValueError:
        return False

models_file = os.environ['WORKBUDDY_VBS_SETUP_MODELS_FILE']
api_base_url = os.environ['WORKBUDDY_VBS_SETUP_API_BASE_URL']
api_key = os.environ['WORKBUDDY_VBS_SETUP_API_KEY']
available_models = json.loads(os.environ['WORKBUDDY_VBS_SETUP_AVAILABLE_MODELS'])
selected_indices = json.loads(os.environ['WORKBUDDY_VBS_SETUP_SELECTED_INDICES'])

with open(models_file, 'r', encoding='utf-8') as f:
    models = json.load(f)

updated = 0
skipped = 0

# Update selected models in models.json
for idx in selected_indices:
    if idx < 0 or idx >= len(available_models):
        continue
    
    model_id = available_models[idx]['id']
    model_name = available_models[idx]['name']
    
    matches = [m for m in models if m.get('id') == model_id]
    model = next((m for m in matches if not is_local_model(m)), None)
    if model is not None:
        model['url'] = api_base_url
        model['apiKey'] = api_key
        print(f'  已更新：{model_name} ({model_id})')
        updated += 1
    elif matches:
        print(f'  已跳过本地模型：{model_name} ({model_id})')
        skipped += 1
    else:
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
        print(f'  已添加：{model_name} ({model_id})')
        updated += 1

if updated:
    with open(models_file, 'w', encoding='utf-8') as f:
        json.dump(models, f, indent=2, ensure_ascii=False)

print(f'\n完成！共更新或添加 {updated} 个模型，跳过 {skipped} 个本地模型。')
if updated:
    print(f'配置已保存至：{models_file}')
"
    $UpdateSucceeded = $?
} finally {
    foreach ($Name in $PreviousEnvironmentValues.Keys) {
        [Environment]::SetEnvironmentVariable($Name, $PreviousEnvironmentValues[$Name], 'Process')
    }
}

if (-not $UpdateSucceeded) {
    Write-Host "错误：更新 models.json 失败。" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "======================================" -ForegroundColor Green
Write-Host "  配置完成！" -ForegroundColor Green
Write-Host "======================================" -ForegroundColor Green
