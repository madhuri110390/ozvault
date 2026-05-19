# Setup NuGet.exe for Flutter Windows builds
Write-Host "Checking for NuGet.exe..." -ForegroundColor Cyan

# Check if NuGet is already in PATH
$nugetInPath = Get-Command nuget -ErrorAction SilentlyContinue
if ($nugetInPath) {
    Write-Host "NuGet.exe found in PATH: $($nugetInPath.Source)" -ForegroundColor Green
    exit 0
}

# Flutter cache location
$flutterCacheDir = "$env:LOCALAPPDATA\Pub\Cache\bin"
if (-not (Test-Path $flutterCacheDir)) {
    New-Item -ItemType Directory -Path $flutterCacheDir -Force | Out-Null
}

$nugetPath = Join-Path $flutterCacheDir "nuget.exe"

# Check if already downloaded
if (Test-Path $nugetPath) {
    Write-Host "NuGet.exe found in Flutter cache: $nugetPath" -ForegroundColor Green
    exit 0
}

# Download NuGet.exe
Write-Host "NuGet.exe not found. Downloading..." -ForegroundColor Yellow
$nugetUrl = "https://dist.nuget.org/win-x86-commandline/latest/nuget.exe"

try {
    Write-Host "Downloading from: $nugetUrl" -ForegroundColor Cyan
    Invoke-WebRequest -Uri $nugetUrl -OutFile $nugetPath -UseBasicParsing
    
    if (Test-Path $nugetPath) {
        Write-Host "NuGet.exe downloaded successfully to: $nugetPath" -ForegroundColor Green
        Write-Host "Flutter will automatically use this NuGet.exe during builds." -ForegroundColor Cyan
    } else {
        Write-Host "Failed to download NuGet.exe" -ForegroundColor Red
        exit 1
    }
} catch {
    Write-Host "Error downloading NuGet.exe: $_" -ForegroundColor Red
    Write-Host "You can manually download NuGet.exe from: https://www.nuget.org/downloads" -ForegroundColor Yellow
    Write-Host "And place it in: $flutterCacheDir" -ForegroundColor White
    exit 1
}
