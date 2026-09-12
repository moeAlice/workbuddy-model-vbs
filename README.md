# VBS 模型配置工具

一键配置 WorkBuddy 的 VBS 云端模型 API Key。支持交互式模型检测与勾选。

## 功能

- **交互式配置**：分步骤引导用户输入 URL、API Key
- **自动探测模型**：通过 API 检测可用模型，也可使用预定义模型列表
- **勾选配置**：支持交互式选择要配置的模型（可多选或全选）
- **保留本地模型**：自动跳过本地模型（qwen3.6-35b-a3b-pruned-v2），不动它
- **跨平台**：支持 Windows、Linux、macOS

## 使用方式

### Windows (PowerShell)

```powershell
$workbuddySetupScript = [System.Text.Encoding]::UTF8.GetString((New-Object Net.WebClient).DownloadData('https://raw.githubusercontent.com/moeAlice/workbuddy-model-vbs/main/vbs-setup.ps1')).TrimStart([char]0xFEFF); iex $workbuddySetupScript
```

### Linux / macOS (Bash)

```bash
curl -sL https://raw.githubusercontent.com/moeAlice/workbuddy-model-vbs/main/vbs-setup.sh | bash
```

## 交互流程

1. 输入 API Base URL（如 `https://www.666-cloud.com/v1`）
2. 输入 API Key
3. 自动探测可用模型（探测失败则使用预定义列表）
4. 勾选要配置的模型（输入数字或 `all`）
5. 自动更新 `models.json`

## 手动安装

1. 克隆仓库
   ```bash
   git clone https://github.com/moeAlice/workbuddy-model-vbs.git
   cd workbuddy-model-vbs
   ```

2. 运行对应系统的脚本
   - Windows: `$workbuddySetupScript = Get-Content .\vbs-setup.ps1 -Raw -Encoding UTF8; iex $workbuddySetupScript`
   - Linux/macOS: `chmod +x vbs-setup.sh && ./vbs-setup.sh`

3. 按提示输入信息即可完成配置

## 配置位置

配置文件位于: `~/.workbuddy/models.json`

## 默认支持的模型

- GPT-5.5
- GPT-5.6 Luna
- GPT-5.6 Terra
- GPT-5.6 Sol
- GPT-6 Astra
