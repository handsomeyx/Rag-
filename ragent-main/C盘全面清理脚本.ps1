# C盘全面系统清理分析脚本
# 功能：全面扫描C盘可清理文件，生成详细报告，执行安全删除
# 使用方法：以管理员身份运行PowerShell，执行: .\C盘全面清理脚本.ps1

param(
    [switch]$SkipScan,
    [switch]$ExecuteClean,
    [string]$LogPath = "$env:USERPROFILE\Desktop\C盘清理报告"
)

$ErrorActionPreference = "Continue"
$StartTime = Get-Date

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    Write-Host $logMessage
    Add-Content -Path "$LogPath\操作日志.txt" -Value $logMessage -Encoding UTF8
}

function Get-FileInfo {
    param([System.IO.FileInfo]$File)
    return [PSCustomObject]@{
        Path = $File.FullName
        Name = $File.Name
        SizeBytes = $File.Length
        SizeMB = [math]::Round($File.Length / 1MB, 2)
        SizeGB = [math]::Round($File.Length / 1GB, 4)
        Extension = $File.Extension
        LastAccessTime = $File.LastAccessTime
        LastWriteTime = $File.LastWriteTime
        CreationTime = $File.CreationTime
        IsSystemFile = ($File.Attributes -band [System.IO.FileAttributes]::System) -eq [System.IO.FileAttributes]::System
    }
}

function Get-CleanableFiles {
    param(
        [string]$Path,
        [string]$Description,
        [string]$Category,
        [string[]]$IncludePatterns,
        [string[]]$ExcludePatterns,
        [int]$MinSizeMB = 0,
        [int]$MaxAgeDays = 0
    )

    Write-Log "扫描: $Description" "INFO"
    $results = @()

    if (-not (Test-Path $Path)) {
        Write-Log "路径不存在: $Path" "WARN"
        return $results
    }

    foreach ($pattern in $IncludePatterns) {
        try {
            $files = Get-ChildItem -Path $Path -Filter $pattern -Recurse -File -ErrorAction SilentlyContinue |
                     Where-Object { $_.Length -gt ($MinSizeMB * 1MB) }

            if ($MaxAgeDays -gt 0) {
                $cutoffDate = (Get-Date).AddDays(-$MaxAgeDays)
                $files = $files | Where-Object { $_.LastAccessTime -lt $cutoffDate }
            }

            foreach ($file in $files) {
                $fileInfo = Get-FileInfo -File $file
                $fileInfo | Add-Member -NotePropertyName "Description" -NotePropertyValue $Description -Force
                $fileInfo | Add-Member -NotePropertyName "Category" -NotePropertyValue $Category -Force
                $fileInfo | Add-Member -NotePropertyName "SafeToDelete" -NotePropertyValue $true -Force
                $fileInfo | Add-Member -NotePropertyName "BackupRecommended" -NotePropertyValue $false -Force
                $results += $fileInfo
            }
        }
        catch {
            Write-Log "扫描出错 $Path\$pattern : $_" "ERROR"
        }
    }

    return $results
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  C盘全面系统清理分析脚本" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

Write-Log "========== C盘清理分析开始 ==========" "INFO"
Write-Log "开始时间: $StartTime" "INFO"

$cBefore = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -eq 'C' }
Write-Host "[系统信息] C盘可用空间: $([math]::Round($cBefore.Free/1GB, 2)) GB" -ForegroundColor Cyan
Write-Log "C盘清理前可用空间: $([math]::Round($cBefore.Free/1GB, 2)) GB" "INFO"

$allCleanableFiles = @()
$systemCriticalFiles = @()

Write-Host ""
Write-Host "开始全面扫描..." -ForegroundColor Yellow
Write-Log "开始全面扫描..." "INFO"

Write-Host ""
Write-Host "[1/11] 扫描Windows临时文件..." -ForegroundColor Yellow
$tempFiles = Get-CleanableFiles -Path "$env:WINDIR\Temp" -Description "Windows系统临时文件" -Category "系统临时文件" -IncludePatterns @("*.*") -MinSizeMB 1 -MaxAgeDays 7
$allCleanableFiles += $tempFiles
Write-Host "  发现 $($tempFiles.Count) 个文件, 总计 $([math]::Round(($tempFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[2/11] 扫描用户临时文件..." -ForegroundColor Yellow
$userTempFiles = Get-CleanableFiles -Path "$env:TEMP" -Description "用户临时文件" -Category "用户临时文件" -IncludePatterns @("*.*") -MinSizeMB 1 -MaxAgeDays 7
$allCleanableFiles += $userTempFiles
Write-Host "  发现 $($userTempFiles.Count) 个文件, 总计 $([math]::Round(($userTempFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[3/11] 扫描Windows预读取文件..." -ForegroundColor Yellow
$prefetchFiles = Get-CleanableFiles -Path "$env:WINDIR\Prefetch" -Description "Windows预读取文件" -Category "系统缓存" -IncludePatterns @("*.pf") -MinSizeMB 0 -MaxAgeDays 30
$allCleanableFiles += $prefetchFiles
Write-Host "  发现 $($prefetchFiles.Count) 个文件, 总计 $([math]::Round(($prefetchFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[4/11] 扫描Windows更新缓存..." -ForegroundColor Yellow
$updateCache = Get-CleanableFiles -Path "$env:WINDIR\SoftwareDistribution\Download" -Description "Windows更新下载缓存" -Category "Windows更新" -IncludePatterns @("*.*") -MinSizeMB 10
$allCleanableFiles += $updateCache
Write-Host "  发现 $($updateCache.Count) 个文件, 总计 $([math]::Round(($updateCache | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[5/11] 扫描回收站..." -ForegroundColor Yellow
$recycleBin = @()
try {
    $shell = New-Object -ComObject Shell.Application
    $recycleBinFolder = $shell.Namespace(0x0a)
    $items = $recycleBinFolder.Items()
    foreach ($item in $items) {
        $recycleBin += [PSCustomObject]@{
            Path = $item.Path
            Name = $item.Name
            SizeBytes = $item.Size
            SizeMB = [math]::Round($item.Size / 1MB, 2)
            SizeGB = [math]::Round($item.Size / 1GB, 4)
            Extension = [System.IO.Path]::GetExtension($item.Name)
            LastAccessTime = $item.ModifyDate
            LastWriteTime = $item.ModifyDate
            CreationTime = $item.ModifyDate
            Description = "回收站文件"
            Category = "回收站"
            SafeToDelete = $true
            BackupRecommended = $false
        }
    }
} catch {}
$allCleanableFiles += $recycleBin
Write-Host "  发现 $($recycleBin.Count) 个文件, 总计 $([math]::Round(($recycleBin | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan
Write-Log "回收站扫描完成，发现 $($recycleBin.Count) 个文件" "INFO"

Write-Host ""
Write-Host "[6/11] 扫描Internet临时文件..." -ForegroundColor Yellow
$ieCachePaths = @("$env:LOCALAPPDATA\Microsoft\Windows\INetCache")
$edgeCachePaths = @("$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache")
$chromeCachePaths = @("$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache")
$allCache = @()
foreach ($path in ($ieCachePaths + $edgeCachePaths + $chromeCachePaths)) {
    if (Test-Path $path) {
        $cacheFiles = Get-CleanableFiles -Path $path -Description "浏览器缓存 - $(Split-Path $path -Leaf)" -Category "浏览器缓存" -IncludePatterns @("*.*") -MinSizeMB 10 -MaxAgeDays 7
        $allCache += $cacheFiles
    }
}
$allCleanableFiles += $allCache
Write-Host "  发现 $($allCache.Count) 个文件, 总计 $([math]::Round(($allCache | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[7/11] 扫描日志文件..." -ForegroundColor Yellow
$logExtensions = @("*.log", "*.txt", "*.tmp")
$systemLogs = Get-CleanableFiles -Path "$env:WINDIR\Logs" -Description "系统日志文件" -Category "日志文件" -IncludePatterns $logExtensions -MinSizeMB 50 -MaxAgeDays 90
$allCleanableFiles += $systemLogs
Write-Host "  发现 $($systemLogs.Count) 个文件, 总计 $([math]::Round(($systemLogs | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[8/11] 扫描应用程序日志..." -ForegroundColor Yellow
$appLogs = Get-CleanableFiles -Path "$env:LOCALAPPDATA" -Description "应用程序日志" -Category "应用程序日志" -IncludePatterns @("*.log") -MinSizeMB 10 -MaxAgeDays 60
$programDataLogs = Get-CleanableFiles -Path "$env:ProgramData" -Description "ProgramData日志" -Category "应用程序日志" -IncludePatterns @("*.log") -MinSizeMB 10 -MaxAgeDays 60
$allCleanableFiles += $appLogs + $programDataLogs
Write-Host "  发现 $($appLogs.Count + $programDataLogs.Count) 个文件, 总计 $([math]::Round(($appLogs + $programDataLogs | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[9/11] 扫描大型日志文件..." -ForegroundColor Yellow
$largeLogs = Get-CleanableFiles -Path "$env:LOCALAPPDATA" -Description "大型日志文件(>100MB)" -Category "大型日志" -IncludePatterns @("*.log") -MinSizeMB 100
$allCleanableFiles += $largeLogs
Write-Host "  发现 $($largeLogs.Count) 个文件, 总计 $([math]::Round(($largeLogs | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[10/11] 扫描Docker相关文件..." -ForegroundColor Yellow
$dockerPaths = @(
    @{Path="$env:APPDATA\Docker";Desc="Docker配置";Cat="Docker"},
    @{Path="$env:USERPROFILE\.docker";Desc="Docker配置";Cat="Docker"},
    @{Path="$env:LOCALAPPDATA\Docker";Desc="Docker数据";Cat="Docker"},
    @{Path="C:\Program Files\Docker";Desc="Docker安装目录";Cat="Docker"}
)
$dockerFiles = @()
foreach ($dp in $dockerPaths) {
    if (Test-Path $dp.Path) {
        $files = Get-ChildItem -Path $dp.Path -Recurse -File -ErrorAction SilentlyContinue
        foreach ($file in $files) {
            $fileInfo = Get-FileInfo -File $file
            $fileInfo.Description = $dp.Desc
            $fileInfo.Category = $dp.Cat
            $fileInfo.SafeToDelete = $false
            $fileInfo.BackupRecommended = $true
            $dockerFiles += $fileInfo
        }
    }
}
$allCleanableFiles += $dockerFiles
Write-Host "  发现 $($dockerFiles.Count) 个Docker相关文件, 总计 $([math]::Round(($dockerFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[11/11] 扫描不常用的应用程序..." -ForegroundColor Yellow
$unusedApps = @()
$uninstallKeys = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
)
foreach ($key in $uninstallKeys) {
    try {
        $apps = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue |
                Where-Object { $_.InstallLocation -and (Test-Path $_.InstallLocation) } |
                Select-Object DisplayName, InstallLocation, InstallDate, EstimatedSize
        foreach ($app in $apps) {
            if ($app.InstallLocation -and (Test-Path $app.InstallLocation)) {
                $unusedApps += [PSCustomObject]@{
                    Name = $app.DisplayName
                    Path = $app.InstallLocation
                    Category = "应用程序残留"
                    SafeToDelete = $false
                    BackupRecommended = $true
                }
            }
        }
    } catch {}
}
Write-Host "  发现 $($unusedApps.Count) 个已安装应用程序" -ForegroundColor Cyan

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  扫描完成，正在生成报告..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

$totalSize = [math]::Round(($allCleanableFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1GB, 4)
$safeToDeleteSize = [math]::Round(($allCleanableFiles | Where-Object { $_.SafeToDelete -eq $true } | Measure-Object -Property SizeBytes -Sum).Sum / 1GB, 4)
$backupRecommendedSize = [math]::Round(($allCleanableFiles | Where-Object { $_.BackupRecommended -eq $true } | Measure-Object -Property SizeBytes -Sum).Sum / 1GB, 4)

Write-Host ""
Write-Host "========== 清理分析报告 ==========" -ForegroundColor Green
Write-Host ""
Write-Host "[汇总统计]" -ForegroundColor Yellow
Write-Host "  总扫描文件数: $($allCleanableFiles.Count)"
Write-Host "  总可清理大小: $totalSize GB"
Write-Host "  安全删除大小(无需备份): $safeToDeleteSize GB"
Write-Host "  建议备份大小: $backupRecommendedSize GB"
Write-Host ""

Write-Host "[分类统计]" -ForegroundColor Yellow
$categoryStats = $allCleanableFiles | Group-Object -Property Category | Select-Object Name, Count, @{N="SizeMB";E={[math]::Round(($_.Group | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)}}
foreach ($stat in $categoryStats | Sort-Object -Property SizeMB -Descending) {
    Write-Host "  $($stat.Name): $($stat.Count) 个文件, $(($stat.SizeMB)) MB"
}
Write-Host ""

$safeToDeleteFiles = $allCleanableFiles | Where-Object { $_.SafeToDelete -eq $true }
$backupFiles = $allCleanableFiles | Where-Object { $_.BackupRecommended -eq $true }

Write-Host "[安全可删除文件 - 无需备份] (前50个)" -ForegroundColor Green
if ($safeToDeleteFiles.Count -gt 0) {
    $safeToDeleteFiles | Sort-Object -Property SizeBytes -Descending | Select-Object -First 50 | ForEach-Object {
        Write-Host "  [$($_.Category)] $([math]::Round($_.SizeMB, 2)) MB - $($_.Name)" -ForegroundColor Cyan
    }
    if ($safeToDeleteFiles.Count -gt 50) {
        Write-Host "  ... 还有 $($safeToDeleteFiles.Count - 50) 个文件" -ForegroundColor Gray
    }
}
Write-Host ""

Write-Host "[建议备份文件]" -ForegroundColor Yellow
if ($backupFiles.Count -gt 0) {
    $backupFiles | Sort-Object -Property SizeBytes -Descending | Select-Object -First 30 | ForEach-Object {
        Write-Host "  [需要备份] $([math]::Round($_.SizeMB, 2)) MB - $($_.Path)" -ForegroundColor Red
    }
    if ($backupFiles.Count -gt 30) {
        Write-Host "  ... 还有 $($backupFiles.Count - 30) 个文件需要备份" -ForegroundColor Gray
    }
}

$reportPath = "$LogPath\可清理文件清单_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
$allCleanableFiles | Export-Csv -Path $reportPath -Encoding UTF8 -NoTypeInformation
Write-Host ""
Write-Log "详细清单已导出到: $reportPath" "INFO"

$summaryPath = "$LogPath\清理摘要_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
$summary = @"
========== C盘清理分析摘要 ==========
分析时间: $(Get-Date)
C盘清理前可用空间: $([math]::Round($cBefore.Free/1GB, 2)) GB

【统计汇总】
总扫描文件数: $($allCleanableFiles.Count)
总可清理大小: $totalSize GB
安全删除大小(无需备份): $safeToDeleteSize GB
建议备份大小: $backupRecommendedSize GB

【分类明细】
"@
foreach ($stat in $categoryStats | Sort-Object -Property SizeMB -Descending) {
    $summary += "`n  $($stat.Name): $($stat.Count) 个文件, $(($stat.SizeMB)) MB"
}
$summary += @"

【系统关键文件】
本脚本不会自动删除以下类型的系统关键文件:
  - Windows系统核心文件
  - Program Files目录下的程序文件
  - 系统注册表相关文件
  - 驱动程序文件

【备份建议】
以下文件建议在删除前进行备份:
  - Docker相关数据(容器、镜像、卷)
  - 应用程序配置和个人设置
  - 大型日志文件(可能包含重要调试信息)

【删除操作】
如需执行删除，请使用 -ExecuteClean 参数重新运行脚本
"@
Set-Content -Path $summaryPath -Value $summary -Encoding UTF8
Write-Host "清理摘要已保存到: $summaryPath" -ForegroundColor Green
Write-Log "清理摘要已保存到: $summaryPath" "INFO"

if ($ExecuteClean) {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  开始执行安全删除操作..." -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Log "========== 开始执行删除操作 ==========" "INFO"

    $deletedCount = 0
    $deletedSize = 0
    $failedFiles = @()

    $safeToDelete = $allCleanableFiles | Where-Object { $_.SafeToDelete -eq $true }
    foreach ($file in $safeToDelete) {
        try {
            if (Test-Path $file.Path) {
                Remove-Item -Path $file.Path -Force -ErrorAction Stop
                $deletedCount++
                $deletedSize += $file.SizeBytes
                Write-Log "已删除: $($file.Path) ($(($file.SizeMB)) MB)" "INFO"
            }
        }
        catch {
            $failedFiles += $file
            Write-Log "删除失败: $($file.Path) - $_" "ERROR"
        }
    }

    Write-Host ""
    Write-Host "========== 删除操作完成 ==========" -ForegroundColor Green
    Write-Host "  成功删除: $deletedCount 个文件"
    Write-Host "  释放空间: $([math]::Round($deletedSize/1GB, 4)) GB"
    Write-Host "  失败文件: $($failedFiles.Count) 个"
    Write-Log "删除完成 - 成功: $deletedCount 个, 失败: $($failedFiles.Count) 个, 释放: $([math]::Round($deletedSize/1GB, 4)) GB" "INFO"

    if ($failedFiles.Count -gt 0) {
        $failedLog = "$LogPath\删除失败文件_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
        $failedFiles | Export-Csv -Path $failedLog -Encoding UTF8 -NoTypeInformation
        Write-Host "  失败文件清单已保存到: $failedLog" -ForegroundColor Yellow
    }
}

$cAfter = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -eq 'C' }
$freedSpace = [math]::Round(($cAfter.Free - $cBefore.Free)/1GB, 4)
Write-Host ""
Write-Host "========== 当前C盘状态 ==========" -ForegroundColor Cyan
Write-Host "  C盘可用空间: $([math]::Round($cAfter.Free/1GB, 2)) GB"
if ($ExecuteClean) {
    Write-Host "  本次清理释放: $freedSpace GB" -ForegroundColor Green
}
Write-Host ""
Write-Host "报告保存位置: $LogPath" -ForegroundColor Cyan
Write-Host ""
Write-Log "========== C盘清理分析结束 ==========" "INFO"
Write-Log "结束时间: $(Get-Date)" "INFO"
Write-Log "清理后C盘可用空间: $([math]::Round($cAfter.Free/1GB, 2)) GB" "INFO"
