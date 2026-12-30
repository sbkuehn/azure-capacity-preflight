# Pre-deployment capacity checklist

The checklist from [Boxed In: Working With Azure's Region Constraints](https://wrongroadsworthtaking.com/post/boxed-in-working-with-azure-s-region-constraints-instead-of-getting-surprised-by-them/), kept here as a standalone reference you can copy into a design review or a runbook.

- [ ] Ran `scripts/preflight-check.sh` (or `az vm list-skus` manually) against every target region and SKU family, not just the primary one
- [ ] Confirmed both Total Regional vCPU quota *and* the specific VM-family quota have headroom, not just one of the two
- [ ] Checked spot quota separately if any part of the workload uses spot instances
- [ ] Checked [Resource Health and Service Health](https://learn.microsoft.com/en-us/azure/service-health/) for the target region before finalizing the design
- [ ] Identified which workloads are "must-have-now" versus "can-flex," and reserved Capacity Reservation budget only for the former
- [ ] Avoided hard-pinning to a single availability zone unless there's a documented reason
- [ ] Cross-checked the target region and timeline against the [Azure global infrastructure roadmap](https://azure.microsoft.com/en-us/explore/global-infrastructure/geographies/) for anything landing before you need to go live
- [ ] For GPU or other zero-quota-by-default families, submitted the quota request weeks (not days) ahead of need
- [ ] Added `preflight-check.sh` (or equivalent) to the CI pipeline, not just a one-time manual check
- [ ] Flagged any data residency or sovereignty requirements against upcoming regional launches, in case a better long-term home is on the roadmap
