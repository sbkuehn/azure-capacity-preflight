# Changelog

## v1.0.0

- Initial release: `scripts/preflight-check.sh` checks SKU availability and vCPU quota headroom together across a configurable set of regions and VM families
- Added configurable flags/environment variables for regions, families, VM size prefix, and minimum headroom
- Added usage docs, a standalone pre-deployment checklist, and a sample GitHub Actions workflow
- Companion repo to [Boxed In: Working With Azure's Region Constraints](https://wrongroadsworthtaking.com/post/boxed-in-working-with-azure-s-region-constraints-instead-of-getting-surprised-by-them/)
