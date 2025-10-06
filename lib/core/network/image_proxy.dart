import 'package:flutter/foundation.dart';

class ImageProxy {
  // Multiple CORS proxy options
  static const List<String> _corsProxies = [
    'https://api.allorigins.win/raw?url=',
    'https://cors-anywhere.herokuapp.com/',
    'https://thingproxy.freeboard.io/fetch/',
    'https://api.codetabs.com/v1/proxy?quest=',
  ];
  
  static int _currentProxyIndex = 0;
  
  static String getImageUrl(String originalUrl) {
    if (kIsWeb) {
      // Try different CORS proxies
      final proxy = _corsProxies[_currentProxyIndex % _corsProxies.length];
      if (proxy.contains('allorigins.win')) {
        return '$proxy${Uri.encodeComponent(originalUrl)}';
      } else {
        return '$proxy$originalUrl';
      }
    } else {
      // For mobile/desktop, use original URL
      return originalUrl;
    }
  }
  
  // Try next proxy if current one fails
  static void tryNextProxy() {
    _currentProxyIndex++;
  }
  
  // Get original URL for testing
  static String getOriginalUrl(String originalUrl) {
    return originalUrl;
  }
  
  // Test if URL is accessible
  static Future<bool> testImageUrl(String url) async {
    try {
      // This would need to be implemented with a proper HTTP client
      // For now, we'll just return true and let the UI handle errors
      return true;
    } catch (e) {
      return false;
    }
  }
}
