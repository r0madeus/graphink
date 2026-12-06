import 'app_localizations.dart';

/// Returns a localized human-friendly label for standard relation keys while
/// preserving custom user-defined relation names verbatim.
String localizedRelationLabel(AppLocalizations l10n, String rawType) {
  return switch (rawType.trim().toLowerCase()) {
    'parent' => l10n.relParent,
    'child' => l10n.relChild,
    'basis' => l10n.relBasis,
    'cause' => l10n.relCause,
    'exception' => l10n.relException,
    'contrast' => l10n.relContrast,
    _ => rawType,
  };
}
