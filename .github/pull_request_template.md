## Summary

What does this change and why?

## Testing

How was it verified? List the commands or manual steps.

## Checklist

- [ ] Code, comments, commits and this description are in English
- [ ] `tool/build_core.sh` succeeds
- [ ] `dart run tool/check_l10n.dart` passes
- [ ] `flutter analyze --no-fatal-infos` and `flutter test` pass
- [ ] `(cd rust && cargo test && cargo clippy --all-targets -- -D warnings)` pass
- [ ] Tests were added or updated for behavior changes
- [ ] Docs / README / CHANGELOG updated where needed
- [ ] No secrets or personal vault data in the diff
