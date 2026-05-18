import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:typed_data';

class ImageService {
  // For development, we'll use a more reliable approach
  static Future<Uint8List?> loadImageBytes(String url) async {
    try {
      if (kIsWeb) {
        // For web, we need to handle CORS differently
        // We'll use a fetch request with proper headers
        final response = await http.get(
          Uri.parse(url),
          headers: {
            'User-Agent': 'OZ-Vault-App/1.0',
            'Accept': 'image/*',
            'Origin': 'http://localhost:3000', // This might help with CORS
          },
        );
        
        if (response.statusCode == 200) {
          return response.bodyBytes;
        } else {
          print('Failed to load image: ${response.statusCode}');
          return null;
        }
      } else {
        // For mobile/desktop, direct request should work
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          return response.bodyBytes;
        }
        return null;
      }
    } catch (e) {
      print('Error loading image: $e');
      return null;
    }
  }
  
  // Alternative: Use a working CORS proxy
  static String getWorkingProxyUrl(String originalUrl) {
    if (originalUrl.isEmpty) return '';

    // 1. Resolve relative URLs to absolute URLs
    String resolvedUrl = originalUrl;
    if (!originalUrl.startsWith('http://') && !originalUrl.startsWith('https://')) {
      final base = 'https://openzippers.com';
      resolvedUrl = originalUrl.startsWith('/')
          ? '$base$originalUrl'
          : '$base/$originalUrl';
    }

    // 2. Only use proxy on Web to bypass CORS. On mobile/desktop, use direct URL.
    if (kIsWeb) {
      return 'https://images.weserv.nl/?url=${Uri.encodeComponent(resolvedUrl)}';
    } else {
      return resolvedUrl;
    }
  }
  
  // Test if an image URL is accessible
  static Future<bool> testImageAccessibility(String url) async {
    try {
      final response = await http.head(Uri.parse(url));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}
