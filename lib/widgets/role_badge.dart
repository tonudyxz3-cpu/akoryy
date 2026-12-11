import 'package:flutter/material.dart';
import '../models/app_role.dart';

class RoleBadge extends StatelessWidget {
  final AppRole role;
  final bool compact;
  final bool isBoost;

  const RoleBadge({
    super.key,
    required this.role,
    this.compact = false,
    this.isBoost = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLegend = role == AppRole.legend;
    final isAdmin = role == AppRole.admin;
    final fg = role.foregroundColor;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: role.solidColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isAdmin
              ? const Color(0xFFFFFFFF)
              : const Color(0xFF3F3F46),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLegend || isAdmin || isBoost) ...[
            Icon(
              isAdmin
                  ? Icons.shield_rounded
                  : isBoost
                      ? Icons.bolt_rounded
                      : Icons.workspace_premium_rounded,
              size: compact ? 11 : 13,
              color: fg,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            role.label,
            style: TextStyle(
              fontSize: compact ? 10.5 : 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
