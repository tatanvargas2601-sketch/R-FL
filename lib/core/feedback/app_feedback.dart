import 'package:flutter/material.dart';

enum AppFeedbackType { success, error, info }

final appScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

void showAppFeedback({
  required String message,
  AppFeedbackType type = AppFeedbackType.success,
}) {
  final messenger = appScaffoldMessengerKey.currentState;
  if (messenger == null) return;

  final backgroundColor = switch (type) {
    AppFeedbackType.success => const Color(0xFF187A36),
    AppFeedbackType.error => const Color(0xFFB42318),
    AppFeedbackType.info => const Color(0xFF475569),
  };
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
}
