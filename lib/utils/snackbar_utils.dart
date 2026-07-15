import 'package:flutter/material.dart';
import '../utils/app_theme.dart';

class SnackbarUtils {
  static void show(
    BuildContext context, {
    required String message,
    bool isSuccess = false,
    bool isError = false,
    IconData? icon,
  }) {
    final color = isSuccess
        ? Colors.green
        : isError
        ? AppTheme.accent
        : const Color(0xFF2A2A2A);

    final iconData =
        icon ??
        (isSuccess
            ? Icons.check_circle_rounded
            : isError
            ? Icons.error_rounded
            : Icons.info_rounded);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        duration: const Duration(seconds: 3),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withAlpha(80), width: 0.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(150),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withAlpha(25),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(iconData, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
