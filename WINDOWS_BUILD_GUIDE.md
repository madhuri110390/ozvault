# Windows Build Guide for OZ Vault

## Prerequisites

1. **Visual Studio 2022** (Community, Professional, or Enterprise)
   - Install with "Desktop development with C++" workload
   - Include Windows 10/11 SDK
   - Include CMake tools for Visual Studio

2. **Flutter SDK** (3.10.0 or later)
   - Add Flutter to your PATH
   - Run `flutter doctor` to verify installation

3. **Git** (for version control)

## Building the Windows Executable

### Method 1: Using the Build Script (Recommended)

1. Open Command Prompt or PowerShell as Administrator
2. Navigate to the project directory
3. Run the build script:
   ```cmd
   build_windows.bat
   ```

### Method 2: Manual Build

1. Open Command Prompt or PowerShell
2. Navigate to the project directory
3. Run the following commands:

```cmd
# Clean previous builds
flutter clean

# Get dependencies
flutter pub get

# Generate code
flutter packages pub run build_runner build --delete-conflicting-outputs

# Build for Windows (Release)
flutter build windows --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release
```

## Troubleshooting Common Issues

### Issue 1: "Not Responding" Error

**Problem**: The .exe file shows "Not Responding" and crashes.

**Solutions**:

1. **Check Dependencies**:
   ```cmd
   flutter doctor -v
   ```
   Ensure all Windows dependencies are properly installed.

2. **Build in Debug Mode First**:
   ```cmd
   flutter build windows --debug
   ```
   Test the debug version before building release.

3. **Check Windows Defender**:
   - Add the build directory to Windows Defender exclusions
   - The path is usually: `build\windows\runner\Release\`

4. **Run from Command Line**:
   ```cmd
   cd build\windows\runner\Release
   ozvault.exe
   ```
   This will show error messages in the console.

### Issue 2: Missing DLL Files

**Problem**: "The program can't start because [DLL] is missing"

**Solutions**:

1. **Install Visual C++ Redistributable**:
   - Download and install "Microsoft Visual C++ Redistributable for Visual Studio 2022"
   - Both x64 and x86 versions

2. **Check Flutter Installation**:
   ```cmd
   flutter doctor
   ```
   Ensure all components are properly installed.

### Issue 3: Build Failures

**Problem**: Build process fails with errors

**Solutions**:

1. **Clean and Rebuild**:
   ```cmd
   flutter clean
   flutter pub get
   flutter build windows --release
   ```

2. **Check CMake Version**:
   ```cmd
   cmake --version
   ```
   Should be 3.14 or later.

3. **Update Flutter**:
   ```cmd
   flutter upgrade
   ```

### Issue 4: Plugin Issues

**Problem**: Plugins don't work on Windows

**Solutions**:

1. **Check Plugin Compatibility**:
   - Some plugins may not support Windows
   - Check plugin documentation for Windows support

2. **Use Windows-Specific Implementations**:
   - The app includes Windows-specific implementations for problematic plugins
   - These are automatically used when building for Windows

## Windows-Specific Features

### Secure Storage
- Uses file-based storage instead of Windows Credential Manager
- Data is encrypted and stored in `%LOCALAPPDATA%\OZVault\`

### Downloads
- Uses foreground downloads instead of background downloads
- Downloads are managed by the main application thread

### Database
- Uses SQLite with Windows-specific configuration
- Database files are stored in the application directory

## File Locations

### Build Output
- **Debug**: `build\windows\runner\Debug\ozvault.exe`
- **Release**: `build\windows\runner\Release\ozvault.exe`

### Application Data
- **Storage**: `%LOCALAPPDATA%\OZVault\`
- **Logs**: `%LOCALAPPDATA%\OZVault\logs\`
- **Downloads**: `%LOCALAPPDATA%\OZVault\downloads\`

## Performance Optimization

### For Release Builds
1. **Enable Obfuscation**:
   ```cmd
   flutter build windows --release --obfuscate --split-debug-info=build\debug-info
   ```

2. **Optimize Assets**:
   - Compress images and assets
   - Remove unused dependencies

3. **Windows-Specific Optimizations**:
   - The app automatically uses Windows-optimized implementations
   - Background processes are minimized for better performance

## Testing the Build

### Before Distribution
1. **Test on Clean Windows Machine**:
   - Install on a fresh Windows installation
   - Test all functionality

2. **Check Dependencies**:
   - Ensure all required DLLs are included
   - Test on different Windows versions (10, 11)

3. **Performance Testing**:
   - Test with large files
   - Check memory usage
   - Verify download functionality

## Distribution

### Creating Installer
1. **Use NSIS or Inno Setup** to create an installer
2. **Include Visual C++ Redistributable** in the installer
3. **Set proper file associations** if needed

### Portable Version
1. **Zip the entire Release folder**
2. **Include README** with system requirements
3. **Test on target machines**

## Support

If you encounter issues not covered in this guide:

1. **Check Flutter Documentation**: https://docs.flutter.dev/desktop
2. **Windows-Specific Issues**: Check Windows build logs
3. **Plugin Issues**: Check individual plugin documentation

## System Requirements

- **OS**: Windows 10 version 1903 or later, Windows 11
- **Architecture**: x64
- **RAM**: 4GB minimum, 8GB recommended
- **Storage**: 500MB for application, additional space for downloads
- **Network**: Internet connection for API calls and downloads
