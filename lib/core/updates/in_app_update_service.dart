import 'dart:io';

import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

class InAppUpdateService {
  static Future<void> checkForUpdate(BuildContext context) async {
    if (!Platform.isAndroid) return;

    try {
      final AppUpdateInfo info = await InAppUpdate.checkForUpdate();

      debugPrint("Update Availability: ${info.updateAvailability}");

      if (info.updateAvailability ==
          UpdateAvailability.updateAvailable &&
          info.immediateUpdateAllowed) {

        // FORCE UPDATE
        await InAppUpdate.performImmediateUpdate();
      }
    } catch (e) {
      debugPrint("Update Error: $e");
    }
  }
}