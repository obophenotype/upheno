## How to run a uPheno release

1. `cd src/ontology`
2. `sh run.sh make refresh-imports` (a stale or missing `imports/merged_import.owl` breaks the build)
3. `sh prepare_release.sh` (not `make prepare_release`, which is disabled here)
4. Commit the release files on a `release-YYYY-MM-DD` branch, open a PR and merge it once CI passes.
5. On the merged `master`, with `imports/merged_import.owl` from step 2 still in place:
   `sh run.sh make public_release VERSION=YYYY-MM-DD`, with the `data-version` date from `upheno.obo`.

`public_release` is the ODK 1.7 target (`public_release: github` in `upheno-odk.yaml`). It
publishes the GitHub release `vYYYY-MM-DD` straight away: there is no draft to review and
publish by hand. It attaches every release asset, plus `imports/merged_import.owl.gz`, which
CI downloads from the latest release. `run.sh` passes your GitHub token to `gh` (`GH_TOKEN`, or
the token file described in the ODK docs). Without `VERSION=`, the tag is today's date.

## uPheno 2 editors workflows

### Prepare patterns for matching

This is the first step in the uPheno 2 release process. It prepares the patterns for matching by copying them to a specific directory.

```bash
cd src/ontology
make prepare_patterns_for_matching
```

### Prepare changed patterns

Prepares the changed patterns by copying them to a specific directory. This process takes the original uPheno patterns curated by the uPheno team and prepares them for generating the final ontology. For example, this step ensures that pattern labels are updated and definitions as well.

```bash
cd src/ontology
make prepare_changed_patterns
```

