# Capsule surfaces

`CapsuleSurface` (`lib/ui/locus_ui.dart`) is Locus's semantic capsule primitive.
Capsules are a **functional signal for compact, single-line floating controls**, not a
global corner style. The base Calm Paper geometry (`AppTokens.radiusXs/Sm/Md/Lg`) stays
unchanged for every surface and layout container.

## Where capsules are allowed

- Filter and tag chips, mode toggles, compact toolbar chips.
- Floating status/action pills over the canvas or note view.
- Mobile formatting pill and bottom action pill (their existing containers already use
  `AppTokens.radiusFull`).
- Compact badges/counters (already `LocusBadge`).

## Where capsules are not allowed

- Cards, dialogs, modals, popovers, sidebars, panels, lists.
- Inputs, text fields, search fields and form controls.
- Tabs, breadcrumbs, menus and primary/secondary buttons.
- Multi-line labels or content with more than one interactive target. Use the normal
  concentric radii instead.

## Geometry and states

| Property | Compact | Regular | Touch (visual) |
|---|---|---|---|
| Height | 28 | 32 | 36 + invisible 44px hit target |
| Horizontal padding | 10 | 12 | 14 |
| Shape | `StadiumBorder` (`radiusFull`) | `StadiumBorder` | `StadiumBorder` |
| Label | `textKicker` (pointer) | `textMeta` | `textMeta` |

- Single line only: `maxLines: 1` + `TextOverflow.ellipsis`.
- Optional leading icon is `AppTokens.iconXs`; no trailing multi-action content.
- Neutral rest surface: `elevated` at 65% alpha, `inkSecondary` label.
- Selected: `activeBg` surface, `accentPrimary` label (weight 600).
- Destructive: `signalRec` at 14% alpha surface, `signalRec` label.
- Hover uses `hoverBg`; no decorative shadows, gradients or raw hex colors.
- Touch layouts keep the compact visual capsule but expand the hit target to
  `kMinTouchTarget` (44px).

## Adoption

Initial rollout (2027-01-02): `LocusPillChip`, Base view mode toggles, graph filter
chips, Settings category chips, and RSS filter/mode chips. New capsule usages should go
through `CapsuleSurface` and be checked with the capsule goldens
(`test/capsule_golden_test.dart`) plus the existing desktop/mobile goldens.
