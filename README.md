# OZ Vault

A secure Flutter application for storing and playing encrypted media files. OZ Vault provides a protected client for accessing purchased content from the OZ platform.

## Features

- **Secure Authentication**: Login with OZ platform credentials
- **Encrypted Storage**: All media files are encrypted at rest using AES-GCM
- **Media Playback**: Play audio, video, view images and PDFs within the app
- **No Export/Share**: Content can only be viewed within the app
- **Delta Sync**: Efficient synchronization of purchased items
- **Cross-Platform**: Supports Android, iOS, Windows, macOS, Linux, and Web

## Tech Stack

- **Flutter**: Cross-platform UI framework
- **State Management**: hooks_riverpod
- **Models**: freezed + json_serializable
- **HTTP**: dio + retrofit
- **Routing**: go_router
- **Storage**: flutter_secure_storage + drift (SQLite)
- **Downloads**: background_downloader
- **Cryptography**: cryptography (AES-GCM + HKDF)
- **Media**: just_audio, video_player, photo_view, native_pdf_view

## Prerequisites

- Flutter SDK (>=3.10.0)
- Dart SDK (>=3.0.0)
- Android Studio / VS Code
- Android SDK (for Android development)
- Xcode (for iOS development)
- Visual Studio (for Windows development)
- Xcode Command Line Tools (for macOS development)
- Linux development tools (for Linux development)

## Installation

1. **Clone the repository**
   ```bash
   git clone <repository-url>
   cd oz_vault
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Generate code**
   ```bash
   flutter packages pub run build_runner build
   ```

4. **Configure environment**
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

## Configuration

### Environment Variables

Create a `.env` file in the project root:

```env
BASE_URL=https://your-api-endpoint.com
DEBUG=true
LOG_HTTP=true
```

### Compile-time Configuration

The app requires a `BASE_URL` to be provided at compile time:

```bash
# For development
flutter run --dart-define=BASE_URL=https://dev-api.example.com --dart-define=DEBUG=true

# For production
flutter build apk --dart-define=BASE_URL=https://api.example.com --dart-define=DEBUG=false
```

## Building and Running

### Quick Start (Cross-Platform)

Use the provided build scripts for easy cross-platform building:

```bash
# Build all platforms (Unix/Linux/macOS)
./build_all_platforms.sh --all

# Build all platforms (Windows)
build_all_platforms.bat --all

# Build specific platform
./build_all_platforms.sh --platform web
./build_all_platforms.sh --platform android
./build_all_platforms.sh --platform ios
./build_all_platforms.sh --platform windows
./build_all_platforms.sh --platform macos
./build_all_platforms.sh --platform linux

# Build in debug mode
./build_all_platforms.sh --debug --all
```

### Development

```bash
# Run on Web (Chrome)
flutter run -d chrome --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=true

# Run on Android
flutter run --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=true

# Run on iOS
flutter run -d ios --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=true

# Run on Windows
flutter run -d windows --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=true

# Run on macOS
flutter run -d macos --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=true

# Run on Linux
flutter run -d linux --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=true
```

### Production Builds

#### Web

```bash
# Build Web app
flutter build web --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --web-renderer html --release
```

#### Android

```bash
# Build APK
flutter build apk --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release --obfuscate --split-debug-info=build/debug-info

# Build App Bundle (recommended for Play Store)
flutter build appbundle --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release --obfuscate --split-debug-info=build/debug-info
```

#### iOS

```bash
# Build iOS app
flutter build ios --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release --no-codesign
```

#### Windows

```bash
# Build Windows executable
flutter build windows --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release
```

#### macOS

```bash
# Build macOS app
flutter build macos --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release
```

#### Linux

```bash
# Build Linux app
flutter build linux --dart-define=BASE_URL=https://dev-streaming.openzippers.com --dart-define=DEBUG=false --release
```

## Android Permissions

The app requires the following permissions (automatically configured):

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.WAKE_LOCK" />
```

## Windows Paths

On Windows, the app stores data in:
- **User Data**: `%LOCALAPPDATA%/oz_vault/`
- **Downloads**: `%LOCALAPPDATA%/oz_vault/downloads/`
- **Encrypted Files**: `%LOCALAPPDATA%/oz_vault/encrypted/`
- **Database**: `%LOCALAPPDATA%/oz_vault/oz_vault.db`

## Security Features

### File Protection
- All files stored in app sandbox only
- No external storage access
- Encrypted file storage with AES-GCM
- Secure key derivation using HKDF
- Automatic cleanup of temporary files

### App Security
- Screenshot protection for sensitive content
- No share sheets or export functionality
- Secure clipboard handling
- Root/jailbreak detection (basic)

### Network Security
- HTTPS-only communication
- Bearer token authentication
- Automatic token refresh
- Request/response logging (debug only)

## API Endpoints

The app communicates with the following endpoints:

- `POST /api/v1/login` - User authentication
- `GET /api/v1/user` - Get user profile
- `GET /api/downloads` - Get manifest of available items

### Authentication
```json
POST /api/v1/login
{
  "email": "user@example.com",
  "password": "password"
}

Response:
{
  "success": true,
  "message": "Login successful",
  "data": {
    "user": {
      "id": 1,
      "name": "John Doe",
      "username": "johndoe",
      "email": "user@example.com",
      "avatar_url": "https://...",
      "mobile_number": "+1234567890",
      "role_id": 2,
      "wallet_amount": 0,
      "gender": "male",
      "country_id": 1,
      "state_id": 1,
      "city_id": 1,
      "email_verified_at": "2024-01-01T00:00:00.000000Z",
      "created_at": "2024-01-01T00:00:00.000000Z"
    },
    "token": "1|abc123...",
    "token_type": "Bearer"
  }
}
```

### Manifest
```json
GET /api/downloads?since=2023-01-01T00:00:00Z&cursor=...

Response:
{
  "items": [
    {
      "id": "item123",
      "type": "song",
      "title": "Song Title",
      "artist": "Artist Name",
      "cover_url": "https://...",
      "stream_url": "https://...",
      "download_url": "https://...",
      "bytes": 1024000,
      "checksum_sha256": "abc123...",
      "version": 1,
      "purchased_at": "2023-01-01T00:00:00Z",
      "expires_at": "2023-01-01T05:00:00Z"
    }
  ],
  "cursor": "next_cursor",
  "has_more": true
}
```

## Testing

Run the test suite:

```bash
# Run all tests
flutter test

# Run specific test file
flutter test test/unit/crypto_service_test.dart

# Run with coverage
flutter test --coverage
```

## Code Generation

The project uses code generation for models and API clients:

```bash
# Generate code
flutter packages pub run build_runner build

# Watch for changes
flutter packages pub run build_runner watch

# Clean and rebuild
flutter packages pub run build_runner build --delete-conflicting-outputs
```

## Architecture

The app follows a feature-first architecture:

```
lib/
├── core/                    # Core services and utilities
│   ├── env/                # Environment configuration
│   ├── network/            # HTTP client and interceptors
│   ├── crypto/             # Encryption services
│   ├── storage/            # Secure storage
│   ├── logging/            # Logging utilities
│   └── security/           # Security constraints
├── features/               # Feature modules
│   ├── auth/               # Authentication
│   ├── manifest/           # Item manifest and sync
│   ├── downloads/          # Download management
│   ├── player/             # Media players
│   └── viewers/            # Media viewers
├── app.dart                # Main app widget
├── main.dart               # App entry point
└── router.dart             # Navigation routing
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Run the test suite
6. Submit a pull request

## License

This project is proprietary software. All rights reserved.

## Support

For support and questions, please contact the development team.
