import 'package:flutter/material.dart';

import '../core/models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Bottom sheet listing the active categories; returns the chosen category id (or null).
Future<int?> showCategorySheet(
    BuildContext context, List<CategoryInfo> categories, int? currentId, String merchant) {
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Category for "$merchant"',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            if (categories.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Text('Categories could not be loaded.')),
            for (final c in categories)
              ListTile(
                leading: InitialAvatar(c.name[0],
                    fg: CategoryStyle.of(c.name).fg, bg: CategoryStyle.of(c.name).bg, size: 36),
                title: Text(c.name),
                trailing: c.id == currentId ? const Icon(Icons.check, color: AppColors.primary) : null,
                onTap: () => Navigator.pop(ctx, c.id),
              ),
          ],
        ),
      ),
    ),
  );
}
