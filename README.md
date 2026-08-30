# Azure Capacity Preflight
## Author

Shannon Eldridge-Kuehn ([Cloudy Musings](https://www.shankuehn.io))

Companion repo to [Boxed In: Working With Azure's Region Constraints Instead of Getting Surprised By Them](https://www.shankuehn.io/post/boxed-in-working-with-azure-s-region-constraints-instead-of-getting-surprised-by-them) on Cloudy Musings.

A vCPU quota increase does not mean Azure has physical hardware waiting for you. Deployment success depends on two separate gates: your subscription's quota, and whatever physical capacity Azure actually has in that region and zone at that moment. Passing one doesn't guarantee the other, and most teams only find that out when an `AllocationFailed` error shows up mid-deployment.

This repo is one script: a preflight check that looks at both gates together, for as many regions and VM families as you throw at it, so a capacity gap fails in CI or a scheduled job instead of in production.

## What it checks

For every region you give it, the script:

1. Runs `az vm list-skus` to confirm the SKU is actually offered there, and surfaces any zone restrictions.
2. Runs `az vm list-usage` for each VM family you care about, compares current usage against your quota limit, and flags anything below a headroom threshold you set.

Both checks run for every region/family combination in one pass, and the script exits non-zero if anything fails, so it's safe to drop straight into a pipeline.

## Requirements

- [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli), logged in (`az login`) with at least Reader access to the subscription you're checking
- [`jq`](https://jqlang.org/) for parsing the CLI's JSON output

## Quick start

```bash
git clone https://github.com/sbkuehn/azure-capacity-preflight.git
cd azure-capacity-preflight
chmod +x scripts/preflight-check.sh
./scripts/preflight-check.sh
```

Running it with no arguments checks a default set of regions (`eastus`, `eastus2`, `westus3`, `southcentralus`) and VM families (`standardDDSv5Family`, `standardNCASv3_T4Family`) with an 8 vCPU minimum headroom. Override any of that with flags:

```bash
./scripts/preflight-check.sh \
  --regions eastus,westus3 \
  --families standardDDSv5Family,standardNCASv3_T4Family \
  --vm-size-prefix Standard_D \
  --min-headroom 16
```

Or with environment variables, if that fits your pipeline better:

```bash
REGIONS=eastus,westus3 MIN_HEADROOM=16 ./scripts/preflight-check.sh
```

Run `./scripts/preflight-check.sh --help` for the full flag list.

## Sample output

```
== Region: eastus ==
Name                    Zones      Restrictions
----------------------  ---------  --------------
Standard_D2s_v5         1,2,3
Standard_D4s_v5         1,2,3
Standard_D8s_v5         1,2       NotAvailableForSubscription
  [OK]   standardDDSv5Family in eastus: 42 vCPU headroom
  [FAIL] standardNCASv3_T4Family in eastus: only 0 vCPU headroom (limit 0, used 0)
```

A `FAIL` here doesn't necessarily mean something is broken. It's the script doing its job: telling you, before you deploy, that this family needs a quota request in this region before you build on top of it.

## Wiring it into CI

See [`examples/github-actions-preflight.yml`](examples/github-actions-preflight.yml) for a sample GitHub Actions workflow that runs the check on every pull request touching your Terraform or Bicep, using a service principal with Reader access.

## Docs

- [`docs/usage.md`](docs/usage.md): how the two checks work under the hood, how to read `restrictions.reasonCode`, and how to extend the script with more families
- [`docs/checklist.md`](docs/checklist.md): the pre-deployment checklist from the blog post, as a standalone reference

## Related reading

- [Boxed In: Working With Azure's Region Constraints](https://www.shankuehn.io/post/boxed-in-working-with-azure-s-region-constraints-instead-of-getting-surprised-by-them) (the post this repo accompanies)
- [Azure Quotas overview](https://learn.microsoft.com/en-us/azure/quotas/quotas-overview)
- [Increase VM-family vCPU quotas](https://learn.microsoft.com/en-us/azure/quotas/per-vm-quota-requests)
- [Increase regional vCPU quotas](https://learn.microsoft.com/en-us/azure/quotas/regional-quota-requests)
- [On-demand capacity reservation overview](https://learn.microsoft.com/en-us/azure/virtual-machines/capacity-reservation-overview)
- [Azure Service Health documentation](https://learn.microsoft.com/en-us/azure/service-health/)

## License

MIT. See [LICENSE](LICENSE).
