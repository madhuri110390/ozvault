import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'app.dart';

void main() {
  runApp(const ProviderScope(child: OZVaultApp()));
}