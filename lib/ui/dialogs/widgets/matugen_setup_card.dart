import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../logic/matugen_theme_service.dart';
import '../../../theme/quire_theme.dart';
import '../../common/corner_toast.dart';

/// Setup guidance shown when the Matugen world is selected but its generated
/// palette is unavailable.
class MatugenSetupCard extends StatelessWidget {
  const MatugenSetupCard({super.key, required this.service, required this.onRecheck});

  final MatugenThemeService service;
  final Future<void> Function() onRecheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invalid = service.status == MatugenThemeStatus.invalidPalette;
    return Container(
      key: const Key('matugen-setup-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(QuireSpace.m),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(QuireRadius.m),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            invalid ? 'Invalid Matugen palette' : 'Matugen setup required',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: QuireSpace.xs),
          Text(
            invalid
                ? 'Sheaf found ${service.filePath}, but it does not contain a valid light/dark palette. The last valid palette is still in use.'
                : 'Sheaf reads ${service.filePath}. Install the bundled template and configure Matugen to generate it.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: QuireSpace.s),
          Text(
            '1. Copy the setup commands below.\n'
            '2. Paste them into a terminal and run them.\n'
            '3. Generate a palette with matugen image <wallpaper>.\n'
            '4. Return here and choose Recheck.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: QuireSpace.m),
          Wrap(
            spacing: QuireSpace.s,
            runSpacing: QuireSpace.s,
            children: [
              FilledButton.icon(
                key: const Key('matugen-copy-setup'),
                onPressed: () => _copySetup(context),
                icon: const Icon(Icons.content_copy_outlined, size: 16),
                label: const Text('Copy setup commands'),
              ),
              OutlinedButton.icon(
                key: const Key('matugen-recheck'),
                onPressed: onRecheck,
                icon: const Icon(Icons.refresh_outlined, size: 16),
                label: const Text('Recheck'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copySetup(BuildContext context) async {
    final template = await rootBundle.loadString('assets/matugen/sheaf.json');
    await Clipboard.setData(ClipboardData(text: matugenSetupCommands(template)));
    if (!context.mounted) return;
    CornerToast.show(
      context,
      message: 'Copied Matugen setup commands',
      icon: Icons.content_copy_outlined,
    );
  }
}

/// Ready-to-run commands for installing the bundled Matugen template.
///
/// The script intentionally does not edit `config.toml`; it prints the block
/// to append so existing Matugen configuration is never overwritten.
String matugenSetupCommands(String template) =>
    '''
mkdir -p "\$HOME/.config/matugen/templates" "\$HOME/.config/sheaf"
cat > "\$HOME/.config/matugen/templates/sheaf.json" <<'SHEAF_TEMPLATE'
$template
SHEAF_TEMPLATE

printf '\\nAdd this block to ~/.config/matugen/config.toml:\\n\\n'
cat <<'SHEAF_CONFIG'
[templates.sheaf]
input_path = '~/.config/matugen/templates/sheaf.json'
output_path = '~/.config/sheaf/sheaf.json'
SHEAF_CONFIG

printf '\\nThen run: matugen image /path/to/wallpaper.jpg\\n'
''';
