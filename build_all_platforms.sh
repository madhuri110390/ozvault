#!/bin/bash

# OZ Vault - Cross-Platform Build Script
# This script builds the app for all supported platforms

set -e

echo "🚀 OZ Vault - Cross-Platform Build Script"
echo "=========================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if Flutter is installed
if ! command -v flutter &> /dev/null; then
    print_error "Flutter is not installed or not in PATH"
    exit 1
fi

# Check if FVM is available
if command -v fvm &> /dev/null; then
    FLUTTER_CMD="fvm flutter"
    print_status "Using FVM Flutter"
else
    FLUTTER_CMD="flutter"
    print_status "Using system Flutter"
fi

# Get Flutter version
FLUTTER_VERSION=$($FLUTTER_CMD --version | head -n 1)
print_status "Flutter version: $FLUTTER_VERSION"

# Clean and get dependencies
print_status "Cleaning project and getting dependencies..."
$FLUTTER_CMD clean
$FLUTTER_CMD pub get

# Generate code
print_status "Generating code..."
$FLUTTER_CMD packages pub run build_runner build --delete-conflicting-outputs

# Generate app icons
print_status "Generating app icons..."
$FLUTTER_CMD packages pub run flutter_launcher_icons:main

# Build configurations
//BASE_URL="https://dev-streaming.openzippers.com"
BASE_URL="https://openzippers.com"
DEBUG_FLAG="true"

# Function to build for a specific platform
build_platform() {
    local platform=$1
    local build_type=$2
    
    print_status "Building for $platform ($build_type)..."
    
    case $platform in
        "web")
            $FLUTTER_CMD build web \
                --dart-define=BASE_URL=$BASE_URL \
                --dart-define=DEBUG=$DEBUG_FLAG \
                --web-renderer html \
                --release
            print_success "Web build completed"
            ;;
        "android")
            if [ "$build_type" = "debug" ]; then
                $FLUTTER_CMD build apk \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --debug
            else
                $FLUTTER_CMD build apk \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --release \
                    --obfuscate \
                    --split-debug-info=build/debug-info
            fi
            print_success "Android build completed"
            ;;
        "ios")
            if [ "$build_type" = "debug" ]; then
                $FLUTTER_CMD build ios \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --debug \
                    --no-codesign
            else
                $FLUTTER_CMD build ios \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --release \
                    --no-codesign
            fi
            print_success "iOS build completed"
            ;;
        "windows")
            if [ "$build_type" = "debug" ]; then
                $FLUTTER_CMD build windows \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --debug
            else
                $FLUTTER_CMD build windows \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --release
            fi
            print_success "Windows build completed"
            ;;
        "macos")
            if [ "$build_type" = "debug" ]; then
                $FLUTTER_CMD build macos \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --debug
            else
                $FLUTTER_CMD build macos \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --release
            fi
            print_success "macOS build completed"
            ;;
        "linux")
            if [ "$build_type" = "debug" ]; then
                $FLUTTER_CMD build linux \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --debug
            else
                $FLUTTER_CMD build linux \
                    --dart-define=BASE_URL=$BASE_URL \
                    --dart-define=DEBUG=$DEBUG_FLAG \
                    --release
            fi
            print_success "Linux build completed"
            ;;
        *)
            print_error "Unknown platform: $platform"
            return 1
            ;;
    esac
}

# Parse command line arguments
BUILD_TYPE="release"
PLATFORMS=()

while [[ $# -gt 0 ]]; do
    case $1 in
        --debug)
            BUILD_TYPE="debug"
            shift
            ;;
        --platform)
            PLATFORMS+=("$2")
            shift 2
            ;;
        --all)
            PLATFORMS=("web" "android" "ios" "windows" "macos" "linux")
            shift
            ;;
        --help)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --debug              Build in debug mode (default: release)"
            echo "  --platform PLATFORM  Build for specific platform"
            echo "  --all                Build for all platforms"
            echo "  --help               Show this help message"
            echo ""
            echo "Platforms: web, android, ios, windows, macos, linux"
            echo ""
            echo "Examples:"
            echo "  $0 --all                    # Build all platforms in release mode"
            echo "  $0 --debug --all            # Build all platforms in debug mode"
            echo "  $0 --platform web           # Build only web in release mode"
            echo "  $0 --debug --platform ios   # Build only iOS in debug mode"
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            echo "Use --help for usage information"
            exit 1
            ;;
    esac
done

# If no platforms specified, default to web
if [ ${#PLATFORMS[@]} -eq 0 ]; then
    PLATFORMS=("web")
fi

print_status "Build type: $BUILD_TYPE"
print_status "Platforms: ${PLATFORMS[*]}"

# Build for each platform
for platform in "${PLATFORMS[@]}"; do
    build_platform "$platform" "$BUILD_TYPE"
done

print_success "All builds completed successfully!"
print_status "Build outputs:"
print_status "  Web: build/web/"
print_status "  Android: build/app/outputs/flutter-apk/"
print_status "  iOS: build/ios/iphoneos/Runner.app"
print_status "  Windows: build/windows/runner/Release/"
print_status "  macOS: build/macos/Build/Products/Release/"
print_status "  Linux: build/linux/x64/release/bundle/"

echo ""
print_success "🎉 OZ Vault cross-platform build completed!"
