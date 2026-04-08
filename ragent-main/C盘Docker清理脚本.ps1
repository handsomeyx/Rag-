# C盘Docker文件清理脚本
# 使用方法：以管理员身份运行PowerShell，执行以下命令

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  C盘Docker文件清理脚本" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# 1. 停止Docker Desktop
Write-Host "[1/4] 停止Docker Desktop..." -ForegroundColor Yellow
Stop-Process -Name "Docker Desktop" -Force -ErrorAction SilentlyContinue
Stop-Process -Name "com.docker*" -Force -ErrorAction SilentlyContinue
wsl --shutdown 2>$null
Write-Host "  Docker Desktop已停止" -ForegroundColor Green

# 2. 删除程序残留
Write-Host ""
Write-Host "[2/4] 删除C:\Program Files\Docker..." -ForegroundColor Yellow
if (Test-Path "C:\Program Files\Docker") {
    Remove-Item "C:\Program Files\Docker" -Recurse -Force
    Write-Host "  C:\Program Files\Docker 已删除" -ForegroundColor Green
} else {
    Write-Host "  C:\Program Files\Docker 不存在或已删除" -ForegroundColor Gray
}

# 3. 删除配置残留
Write-Host ""
Write-Host "[3/4] 删除用户配置目录..." -ForegroundColor Yellow
$configPaths = @(
    "$env:APPDATA\Docker",
    "$env:USERPROFILE\.docker"
)
foreach ($path in $configPaths) {
    if (Test-Path $path) {
        Remove-Item $path -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  $path 已删除" -ForegroundColor Green
    }
}

# 4. 删除WSL虚拟磁盘（重要数据，如需保留请先迁移）
Write-Host ""
Write-Host "[4/4] 删除AppData\Local\Docker..." -ForegroundColor Yellow
$appDataPath = "$env:LOCALAPPDATA\Docker"
if (Test-Path $appDataPath) {
    $size = (Get-ChildItem $appDataPath -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum / 1MB
    Write-Host "  发现Docker数据目录，大小: $([math]::Round($size, 2)) MB" -ForegroundColor Cyan
    Write-Host "  如果需要保留数据，请先迁移后再删除" -ForegroundColor Cyan
    Write-Host "  输入 'Y' 确认删除，'N' 跳过: " -ForegroundColor Yellow -NoNewline
    $confirm = Read-Host
    if ($confirm -eq 'Y') {
        Remove-Item $appDataPath -Recurse -Force
        Write-Host "  $appDataPath 已删除" -ForegroundColor Green
    } else {
        Write-Host "  已跳过" -ForegroundColor Gray
    }
}

# 显示结果
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  清理完成！检查C盘空间：" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -eq 'C' } | ForEach-Object {
    Write-Host "  C盘可用空间: $([math]::Round($_.Free/1GB, 2)) GB" -ForegroundColor $(if ($_.Free/1GB -gt 10) { "Green" } else { "Red" })
}