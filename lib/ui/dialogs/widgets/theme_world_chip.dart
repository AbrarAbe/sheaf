import 'package:material_ui/material_ui.dart';

import '../../../theme/quire_theme.dart';
import '../../../theme/worlds.dart';

/// Semantic status for a runtime theme preview.
enum ThemeWorldStatus { ready, notConfigured, invalidPalette }

/// A selectable theme-world card with a three-color palette preview.
class ThemeWorldChip extends StatelessWidget {
  const ThemeWorldChip({
    super.key,
    required this.world,
    required this.selected,
    required this.onSelected,
    required this.previewColors,
    this.status,
  });

  final ThemeWorld world;
  final bool selected;
  final VoidCallback onSelected;

  /// Accent, surface, and text colors shown in the preview image.
  final List<Color> previewColors;
  final ThemeWorldStatus? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = switch (status) {
      ThemeWorldStatus.ready => previewColors.first,
      ThemeWorldStatus.invalidPalette => theme.colorScheme.error,
      ThemeWorldStatus.notConfigured || null => theme.colorScheme.onSurfaceVariant,
    };
    final statusLabel = switch (status) {
      ThemeWorldStatus.ready => 'Ready',
      ThemeWorldStatus.invalidPalette => 'Invalid palette',
      ThemeWorldStatus.notConfigured => 'Not configured',
      null => null,
    };

    return Semantics(
      button: true,
      selected: selected,
      label: '${world.label} theme',
      child: Material(
        color: selected
            ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.55)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(QuireRadius.m),
        child: InkWell(
          key: Key('world-${world.id}'),
          mouseCursor: SystemMouseCursors.click,
          onTap: onSelected,
          borderRadius: BorderRadius.circular(QuireRadius.m),
          child: SizedBox(
            width: 144,
            height: 113,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(QuireRadius.m),
                border: Border.all(
                  color: selected ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(QuireRadius.m - 1),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var index = 0; index < previewColors.length; index++) ...[
                            Expanded(
                              child: ColoredBox(
                                key: Key('world-preview-${world.id}-$index'),
                                color: previewColors[index],
                              ),
                            ),
                            if (index < previewColors.length - 1)
                              ColoredBox(
                                color: theme.colorScheme.outlineVariant,
                                child: const SizedBox(width: 1),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: theme.colorScheme.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          world.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (statusLabel != null) ...[
                          const SizedBox(height: 2),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                key: Key('world-status-${world.id}'),
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  statusLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: statusColor,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
