# Flutter run script for Windows with NuGet.exe support
# This script ensures NuGet.exe is available before running Flutter

# Check and setup NuGet.exe if needed
Write-Host "Checking for NuGet.exe..." -ForegroundColor Cyan
$nugetInPath = Get-Command nuget -ErrorAction SilentlyContinue

if (-not $nugetInPath) {
    # Run setup script
    $setupScript = Join-Path $PSScriptRoot "setup_nuget.ps1"
    if (Test-Path $setupScript) {
        & $setupScript
    }
    
    # Add NuGet to PATH for this session
    $nugetDir = "$env:LOCALAPPDATA\Pub\Cache\bin"
    if (Test-Path "$nugetDir\nuget.exe") {
        $env:PATH = "$nugetDir;$env:PATH"
        Write-Host "Added NuGet to PATH for this session." -ForegroundColor Green
    }
}

# Run Flutter with all provided arguments
Write-Host "Running Flutter..." -ForegroundColor Cyan
& flutter $args

