# C Drive Comprehensive System Cleanup Script
# Function: Full scan of C drive cleanable files, generate detailed report, execute safe deletion
# Usage: Run PowerShell as Administrator, execute: .\CdriveFullCleanup.ps1

param(
    [switch]$SkipScan,
    [switch]$ExecuteClean,
    [string]$LogPath
)

if (-not $LogPath) {
    $LogPath = Join-Path $PSScriptRoot "CdriveCleanupReport"
}

$ErrorActionPreference = "Continue"
$StartTime = Get-Date

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    Write-Host $logMessage
    Add-Content -Path "$LogPath\OperationLog.txt" -Value $logMessage -Encoding UTF8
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
        [int]$MinSizeMB = 0,
        [int]$MaxAgeDays = 0
    )

    Write-Log "Scanning: $Description" "INFO"
    $results = @()

    if (-not (Test-Path $Path)) {
        Write-Log "Path does not exist: $Path" "WARN"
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
            Write-Log "Scan error $Path\$pattern : $_" "ERROR"
        }
    }

    return $results
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  C Drive Full System Cleanup Script" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

Write-Log "========== C Drive Cleanup Analysis Started ==========" "INFO"
Write-Log "Start Time: $StartTime" "INFO"

$cBefore = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -eq 'C' }
Write-Host "[System Info] C Drive Free Space: $([math]::Round($cBefore.Free/1GB, 2)) GB" -ForegroundColor Cyan
Write-Log "C Drive Free Space Before Cleanup: $([math]::Round($cBefore.Free/1GB, 2)) GB" "INFO"

$allCleanableFiles = @()

Write-Host ""
Write-Host "Starting comprehensive scan..." -ForegroundColor Yellow
Write-Log "Starting comprehensive scan..." "INFO"

Write-Host ""
Write-Host "[1/10] Scanning Windows Temp files..." -ForegroundColor Yellow
$tempFiles = Get-CleanableFiles -Path "$env:WINDIR\Temp" -Description "Windows System Temp Files" -Category "SystemTemp" -IncludePatterns @("*.*") -MinSizeMB 1 -MaxAgeDays 7
$allCleanableFiles += $tempFiles
Write-Host "  Found $($tempFiles.Count) files, Total $([math]::Round(($tempFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[2/10] Scanning User Temp files..." -ForegroundColor Yellow
$userTempFiles = Get-CleanableFiles -Path "$env:TEMP" -Description "User Temp Files" -Category "UserTemp" -IncludePatterns @("*.*") -MinSizeMB 1 -MaxAgeDays 7
$allCleanableFiles += $userTempFiles
Write-Host "  Found $($userTempFiles.Count) files, Total $([math]::Round(($userTempFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[3/10] Scanning Windows Prefetch files..." -ForegroundColor Yellow
$prefetchFiles = Get-CleanableFiles -Path "$env:WINDIR\Prefetch" -Description "Windows Prefetch Files" -Category "SystemCache" -IncludePatterns @("*.pf") -MinSizeMB 0 -MaxAgeDays 30
$allCleanableFiles += $prefetchFiles
Write-Host "  Found $($prefetchFiles.Count) files, Total $([math]::Round(($prefetchFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[4/10] Scanning Windows Update Cache..." -ForegroundColor Yellow
$updateCache = Get-CleanableFiles -Path "$env:WINDIR\SoftwareDistribution\Download" -Description "Windows Update Download Cache" -Category "WindowsUpdate" -IncludePatterns @("*.*") -MinSizeMB 10
$allCleanableFiles += $updateCache
Write-Host "  Found $($updateCache.Count) files, Total $([math]::Round(($updateCache | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[5/10] Scanning Recycle Bin..." -ForegroundColor Yellow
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
            Description = "Recycle Bin Files"
            Category = "RecycleBin"
            SafeToDelete = $true
            BackupRecommended = $false
        }
    }
} catch {}
$allCleanableFiles += $recycleBin
Write-Host "  Found $($recycleBin.Count) files, Total $([math]::Round(($recycleBin | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan
Write-Log "Recycle Bin scan complete, found $($recycleBin.Count) files" "INFO"

Write-Host ""
Write-Host "[6/10] Scanning Internet Cache files..." -ForegroundColor Yellow
$ieCachePaths = @("$env:LOCALAPPDATA\Microsoft\Windows\INetCache")
$edgeCachePaths = @("$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache")
$chromeCachePaths = @("$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache")
$allCache = @()
foreach ($path in ($ieCachePaths + $edgeCachePaths + $chromeCachePaths)) {
    if (Test-Path $path) {
        $cacheFiles = Get-CleanableFiles -Path $path -Description "Browser Cache - $(Split-Path $path -Leaf)" -Category "BrowserCache" -IncludePatterns @("*.*") -MinSizeMB 10 -MaxAgeDays 7
        $allCache += $cacheFiles
    }
}
$allCleanableFiles += $allCache
Write-Host "  Found $($allCache.Count) files, Total $([math]::Round(($allCache | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[7/10] Scanning Log files..." -ForegroundColor Yellow
$logExtensions = @("*.log", "*.txt", "*.tmp")
$systemLogs = Get-CleanableFiles -Path "$env:WINDIR\Logs" -Description "System Log Files" -Category "LogFiles" -IncludePatterns $logExtensions -MinSizeMB 50 -MaxAgeDays 90
$allCleanableFiles += $systemLogs
Write-Host "  Found $($systemLogs.Count) files, Total $([math]::Round(($systemLogs | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[8/10] Scanning Application Logs..." -ForegroundColor Yellow
$appLogs = Get-CleanableFiles -Path "$env:LOCALAPPDATA" -Description "Application Logs" -Category "AppLogs" -IncludePatterns @("*.log") -MinSizeMB 10 -MaxAgeDays 60
$programDataLogs = Get-CleanableFiles -Path "$env:ProgramData" -Description "ProgramData Logs" -Category "AppLogs" -IncludePatterns @("*.log") -MinSizeMB 10 -MaxAgeDays 60
$allCleanableFiles += $appLogs + $programDataLogs
Write-Host "  Found $($appLogs.Count + $programDataLogs.Count) files, Total $([math]::Round(($appLogs + $programDataLogs | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[9/10] Scanning Large Log files..." -ForegroundColor Yellow
$largeLogs = Get-CleanableFiles -Path "$env:LOCALAPPDATA" -Description "Large Log Files (>100MB)" -Category "LargeLogs" -IncludePatterns @("*.log") -MinSizeMB 100
$allCleanableFiles += $largeLogs
Write-Host "  Found $($largeLogs.Count) files, Total $([math]::Round(($largeLogs | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "[10/10] Scanning Docker related files..." -ForegroundColor Yellow
$dockerPaths = @(
    @{Path="$env:APPDATA\Docker";Desc="Docker Config";Cat="Docker"},
    @{Path="$env:USERPROFILE\.docker";Desc="Docker Config";Cat="Docker"},
    @{Path="$env:LOCALAPPDATA\Docker";Desc="Docker Data";Cat="Docker"},
    @{Path="C:\Program Files\Docker";Desc="Docker Install Directory";Cat="Docker"}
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
Write-Host "  Found $($dockerFiles.Count) Docker related files, Total $([math]::Round(($dockerFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)) MB" -ForegroundColor Cyan

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Scan Complete, Generating Report..." -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

$totalSize = [math]::Round(($allCleanableFiles | Measure-Object -Property SizeBytes -Sum).Sum / 1GB, 4)
$safeToDeleteSize = [math]::Round(($allCleanableFiles | Where-Object { $_.SafeToDelete -eq $true } | Measure-Object -Property SizeBytes -Sum).Sum / 1GB, 4)
$backupRecommendedSize = [math]::Round(($allCleanableFiles | Where-Object { $_.BackupRecommended -eq $true } | Measure-Object -Property SizeBytes -Sum).Sum / 1GB, 4)

Write-Host ""
Write-Host "========== Cleanup Analysis Report ==========" -ForegroundColor Green
Write-Host ""
Write-Host "[Summary Statistics]" -ForegroundColor Yellow
Write-Host "  Total Files Scanned: $($allCleanableFiles.Count)"
Write-Host "  Total Cleanable Size: $totalSize GB"
Write-Host "  Safe to Delete Size (No Backup Needed): $safeToDeleteSize GB"
Write-Host "  Backup Recommended Size: $backupRecommendedSize GB"
Write-Host ""

Write-Host "[Category Statistics]" -ForegroundColor Yellow
$categoryStats = $allCleanableFiles | Group-Object -Property Category | Select-Object Name, Count, @{N="SizeMB";E={[math]::Round(($_.Group | Measure-Object -Property SizeBytes -Sum).Sum / 1MB, 2)}}
foreach ($stat in $categoryStats | Sort-Object -Property SizeMB -Descending) {
    Write-Host "  $($stat.Name): $($stat.Count) files, $(($stat.SizeMB)) MB"
}
Write-Host ""

$safeToDeleteFiles = $allCleanableFiles | Where-Object { $_.SafeToDelete -eq $true }
$backupFiles = $allCleanableFiles | Where-Object { $_.BackupRecommended -eq $true }

Write-Host "[Safe to Delete Files - No Backup Needed] (Top 50)" -ForegroundColor Green
if ($safeToDeleteFiles.Count -gt 0) {
    $safeToDeleteFiles | Sort-Object -Property SizeBytes -Descending | Select-Object -First 50 | ForEach-Object {
        Write-Host "  [$($_.Category)] $([math]::Round($_.SizeMB, 2)) MB - $($_.Name)" -ForegroundColor Cyan
    }
    if ($safeToDeleteFiles.Count -gt 50) {
        Write-Host "  ... and $($safeToDeleteFiles.Count - 50) more files" -ForegroundColor Gray
    }
}
Write-Host ""

Write-Host "[Backup Recommended Files]" -ForegroundColor Yellow
if ($backupFiles.Count -gt 0) {
    $backupFiles | Sort-Object -Property SizeBytes -Descending | Select-Object -First 30 | ForEach-Object {
        Write-Host "  [NEED BACKUP] $([math]::Round($_.SizeMB, 2)) MB - $($_.Path)" -ForegroundColor Red
    }
    if ($backupFiles.Count -gt 30) {
        Write-Host "  ... and $($backupFiles.Count - 30) more files need backup" -ForegroundColor Gray
    }
}

$reportPath = "$LogPath\CleanableFilesList_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
$allCleanableFiles | Export-Csv -Path $reportPath -Encoding UTF8 -NoTypeInformation
Write-Host ""
Write-Log "Detailed list exported to: $reportPath" "INFO"

$summaryPath = "$LogPath\CleanupSummary_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
$summary = @"
========== C Drive Cleanup Analysis Summary ==========
Analysis Time: $(Get-Date)
C Drive Free Space Before: $([math]::Round($cBefore.Free/1GB, 2)) GB

【Summary Statistics】
Total Files Scanned: $($allCleanableFiles.Count)
Total Cleanable Size: $totalSize GB
Safe to Delete Size (No Backup Needed): $safeToDeleteSize GB
Backup Recommended Size: $backupRecommendedSize GB

【Category Details】
"@
foreach ($stat in $categoryStats | Sort-Object -Property SizeMB -Descending) {
    $summary += "`n  $($stat.Name): $($stat.Count) files, $(($stat.SizeMB)) MB"
}
$summary += @"

【System Critical Files】
This script will NOT automatically delete the following system critical files:
  - Windows system core files
  - Program files in Program Files directory
  - System registry related files
  - Driver files

【Backup Recommendations】
The following files should be backed up before deletion:
  - Docker related data (containers, images, volumes)
  - Application configurations and personal settings
  - Large log files (may contain important debugging information)

【Deletion Operations】
To execute deletion, please re-run the script with -ExecuteClean parameter
"@
Set-Content -Path $summaryPath -Value $summary -Encoding UTF8
Write-Host "Cleanup summary saved to: $summaryPath" -ForegroundColor Green
Write-Log "Cleanup summary saved to: $summaryPath" "INFO"

if ($ExecuteClean) {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  Starting Safe Delete Operations..." -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Log "========== Starting Delete Operations ==========" "INFO"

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
                Write-Log "Deleted: $($file.Path) ($(($file.SizeMB)) MB)" "INFO"
            }
        }
        catch {
            $failedFiles += $file
            Write-Log "Delete failed: $($file.Path) - $_" "ERROR"
        }
    }

    Write-Host ""
    Write-Host "========== Delete Operations Complete ==========" -ForegroundColor Green
    Write-Host "  Successfully Deleted: $deletedCount files"
    Write-Host "  Space Freed: $([math]::Round($deletedSize/1GB, 4)) GB"
    Write-Host "  Failed Files: $($failedFiles.Count) files"
    Write-Log "Delete complete - Success: $deletedCount, Failed: $($failedFiles.Count), Freed: $([math]::Round($deletedSize/1GB, 4)) GB" "INFO"

    if ($failedFiles.Count -gt 0) {
        $failedLog = "$LogPath\FailedDeleteFiles_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
        $failedFiles | Export-Csv -Path $failedLog -Encoding UTF8 -NoTypeInformation
        Write-Host "  Failed files list saved to: $failedLog" -ForegroundColor Yellow
    }
}

$cAfter = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -eq 'C' }
$freedSpace = [math]::Round(($cAfter.Free - $cBefore.Free)/1GB, 4)
Write-Host ""
Write-Host "========== Current C Drive Status ==========" -ForegroundColor Cyan
Write-Host "  C Drive Free Space: $([math]::Round($cAfter.Free/1GB, 2)) GB"
if ($ExecuteClean) {
    Write-Host "  Space Freed This Session: $freedSpace GB" -ForegroundColor Green
}
Write-Host ""
Write-Host "Report Location: $LogPath" -ForegroundColor Cyan
Write-Host ""
Write-Log "========== C Drive Cleanup Analysis Complete ==========" "INFO"
Write-Log "End Time: $(Get-Date)" "INFO"
Write-Log "C Drive Free Space After: $([math]::Round($cAfter.Free/1GB, 2)) GB" "INFO"
