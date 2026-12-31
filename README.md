# Workflows

The GitHub Actions pipeline shared by my apps.

| Workflow | What it does |
|---|---|
| `image.yml` | Builds one container image and starts it. On the default branch, the exact image that answered becomes `dev`. |
| `promote.yml` | Releases the `dev` image as `X.Y.Z` and `latest` without rebuilding it, or moves `latest` back to an earlier release. |
| `lint-workflows.yml` | Checks the calling repo's workflows with actionlint. |

The release number comes from the calling repo's `VERSION` file, or the next patch once that number has been released.

```yaml
jobs:
  image:
    needs: check
    permissions:
      contents: read
      packages: write
    uses: dodgerbluee/workflows/.github/workflows/image.yml@v1
```

`v1` moves with every change callers can take without editing. `tests/cases.sh` runs the release scripts against a fake registry, and `tests/app` is a tiny image that goes through the real build and release. Releases of this repo are releases of that test app.

Source-available under the PolyForm Noncommercial License 1.0.0.
