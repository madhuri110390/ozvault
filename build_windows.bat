@echo off
echo Building OZ Vault for Windows...

REM Clean previous builds
echo Cleaning previous builds...
if exist "build\windows" rmdir /s /q "build\windows"
if exist "build\windows_runner" rmdir /s /q "build\windows_runner"

REM Get dependencies
echo Getting dependencies...
fvm flutter pub get

REM Generate code
echo Generating code...
fvm flutter packages pub run build_runner build --delete-conflicting-outputs

REM Build for Windows
echo Building Windows executable...
fvm flutter build windows --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release

REM Check if build was successful
if exist "build\windows\runner\Release\ozvault.exe" (
    echo.
    echo ✅ Windows build successful!
    echo Executable location: build\windows\runner\Release\ozvault.exe
    echo.
    echo To run the app:
    echo 1. Navigate to: build\windows\runner\Release\
    echo 2. Double-click ozvault.exe
    echo.
    pause
) else (
    echo.
    echo ❌ Windows build failed!
    echo Please check the error messages above.
    echo.
    pause
)
