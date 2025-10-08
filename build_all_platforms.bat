@echo off
REM OZ Vault - Cross-Platform Build Script for Windows
REM This script builds the app for all supported platforms

echo 🚀 OZ Vault - Cross-Platform Build Script
echo ==========================================

REM Check if Flutter is installed
flutter --version >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Flutter is not installed or not in PATH
    exit /b 1
)

REM Check if FVM is available
fvm --version >nul 2>&1
if %errorlevel% equ 0 (
    set FLUTTER_CMD=fvm flutter
    echo [INFO] Using FVM Flutter
) else (
    set FLUTTER_CMD=flutter
    echo [INFO] Using system Flutter
)

REM Get Flutter version
for /f "tokens=*" %%i in ('%FLUTTER_CMD% --version ^| findstr /r "Flutter"') do set FLUTTER_VERSION=%%i
echo [INFO] Flutter version: %FLUTTER_VERSION%

REM Clean and get dependencies
echo [INFO] Cleaning project and getting dependencies...
%FLUTTER_CMD% clean
%FLUTTER_CMD% pub get

REM Generate code
echo [INFO] Generating code...
%FLUTTER_CMD% packages pub run build_runner build --delete-conflicting-outputs

REM Generate app icons
echo [INFO] Generating app icons...
%FLUTTER_CMD% packages pub run flutter_launcher_icons:main

REM Build configurations
set BASE_URL=https://dev-streaming.openzippers.com
set DEBUG_FLAG=true

REM Parse command line arguments
set BUILD_TYPE=release
set BUILD_ALL=false
set BUILD_WEB=false
set BUILD_ANDROID=false
set BUILD_IOS=false
set BUILD_WINDOWS=false
set BUILD_MACOS=false
set BUILD_LINUX=false

:parse_args
if "%~1"=="" goto :build_start
if "%~1"=="--debug" (
    set BUILD_TYPE=debug
    shift
    goto :parse_args
)
if "%~1"=="--all" (
    set BUILD_ALL=true
    shift
    goto :parse_args
)
if "%~1"=="--platform" (
    if "%~2"=="web" set BUILD_WEB=true
    if "%~2"=="android" set BUILD_ANDROID=true
    if "%~2"=="ios" set BUILD_IOS=true
    if "%~2"=="windows" set BUILD_WINDOWS=true
    if "%~2"=="macos" set BUILD_MACOS=true
    if "%~2"=="linux" set BUILD_LINUX=true
    shift
    shift
    goto :parse_args
)
if "%~1"=="--help" (
    echo Usage: %0 [OPTIONS]
    echo.
    echo Options:
    echo   --debug              Build in debug mode (default: release)
    echo   --platform PLATFORM  Build for specific platform
    echo   --all                Build for all platforms
    echo   --help               Show this help message
    echo.
    echo Platforms: web, android, ios, windows, macos, linux
    echo.
    echo Examples:
    echo   %0 --all                    # Build all platforms in release mode
    echo   %0 --debug --all            # Build all platforms in debug mode
    echo   %0 --platform web           # Build only web in release mode
    echo   %0 --debug --platform ios   # Build only iOS in debug mode
    exit /b 0
)
echo [ERROR] Unknown option: %~1
echo Use --help for usage information
exit /b 1

:build_start
REM If no platforms specified, default to web
if "%BUILD_ALL%"=="false" if "%BUILD_WEB%"=="false" if "%BUILD_ANDROID%"=="false" if "%BUILD_IOS%"=="false" if "%BUILD_WINDOWS%"=="false" if "%BUILD_MACOS%"=="false" if "%BUILD_LINUX%"=="false" (
    set BUILD_WEB=true
)

if "%BUILD_ALL%"=="true" (
    set BUILD_WEB=true
    set BUILD_ANDROID=true
    set BUILD_IOS=true
    set BUILD_WINDOWS=true
    set BUILD_MACOS=true
    set BUILD_LINUX=true
)

echo [INFO] Build type: %BUILD_TYPE%

REM Build for each platform
if "%BUILD_WEB%"=="true" (
    echo [INFO] Building for web (%BUILD_TYPE%)...
    if "%BUILD_TYPE%"=="debug" (
        %FLUTTER_CMD% build web --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --web-renderer html --debug
    ) else (
        %FLUTTER_CMD% build web --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --web-renderer html --release
    )
    echo [SUCCESS] Web build completed
)

if "%BUILD_ANDROID%"=="true" (
    echo [INFO] Building for android (%BUILD_TYPE%)...
    if "%BUILD_TYPE%"=="debug" (
        %FLUTTER_CMD% build apk --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --debug
    ) else (
        %FLUTTER_CMD% build apk --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --release --obfuscate --split-debug-info=build/debug-info
    )
    echo [SUCCESS] Android build completed
)

if "%BUILD_IOS%"=="true" (
    echo [INFO] Building for ios (%BUILD_TYPE%)...
    if "%BUILD_TYPE%"=="debug" (
        %FLUTTER_CMD% build ios --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --debug --no-codesign
    ) else (
        %FLUTTER_CMD% build ios --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --release --no-codesign
    )
    echo [SUCCESS] iOS build completed
)

if "%BUILD_WINDOWS%"=="true" (
    echo [INFO] Building for windows (%BUILD_TYPE%)...
    if "%BUILD_TYPE%"=="debug" (
        %FLUTTER_CMD% build windows --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --debug
    ) else (
        %FLUTTER_CMD% build windows --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --release
    )
    echo [SUCCESS] Windows build completed
)

if "%BUILD_MACOS%"=="true" (
    echo [INFO] Building for macos (%BUILD_TYPE%)...
    if "%BUILD_TYPE%"=="debug" (
        %FLUTTER_CMD% build macos --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --debug
    ) else (
        %FLUTTER_CMD% build macos --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --release
    )
    echo [SUCCESS] macOS build completed
)

if "%BUILD_LINUX%"=="true" (
    echo [INFO] Building for linux (%BUILD_TYPE%)...
    if "%BUILD_TYPE%"=="debug" (
        %FLUTTER_CMD% build linux --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --debug
    ) else (
        %FLUTTER_CMD% build linux --dart-define=BASE_URL=%BASE_URL% --dart-define=DEBUG=%DEBUG_FLAG% --release
    )
    echo [SUCCESS] Linux build completed
)

echo.
echo [SUCCESS] All builds completed successfully!
echo [INFO] Build outputs:
echo [INFO]   Web: build/web/
echo [INFO]   Android: build/app/outputs/flutter-apk/
echo [INFO]   iOS: build/ios/iphoneos/Runner.app
echo [INFO]   Windows: build/windows/runner/Release/
echo [INFO]   macOS: build/macos/Build/Products/Release/
echo [INFO]   Linux: build/linux/x64/release/bundle/
echo.
echo [SUCCESS] 🎉 OZ Vault cross-platform build completed!
