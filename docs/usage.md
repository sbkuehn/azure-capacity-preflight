# Usage

## The two checks

Azure deployment success requires all three of these to be true at once:

1. Your subscription quota permits the request
2. A compatible SKU is available to your subscription in that region
3. Physical capacity satisfies the placement constraints (region, zone, proximity group, etc.)

`preflight-check.sh` checks the first two directly, and gives you an early signal on the third by surfacing SKU-level restrictions before you ever attempt a deployment. It can't guarantee physical capacity exists at the moment you deploy (nothing outside Azure's own allocation engine can), but it removes the two failure modes that are entirely predictable ahead of time: missing quota, and SKUs that are already restricted in a region.

## Reading the SKU table

The first half of each region's output comes from `az vm list-skus`:

```bash
az vm list-skus \
  --location "$region" \
  --size "$VM_SIZE_PREFIX" \
  --all \
  --query "[?resourceType=='virtualMachines'].{name:name, zones:locationInfo[0].zones, restrictions:restrictions[0].reasonCode}" \
  --output table
```

The `zones` column tells you which availability zones the SKU is offered in. A SKU showing only `1,2` instead of `1,2,3` means zone 3 isn't an option there, which matters if your design pins to a specific zone.

The `restrictions` column, when populated, tells you why a SKU isn't available to you right now. The two you'll see most often:

- `NotAvailableForSubscription`: the SKU exists in the region, but your subscription type or offer doesn't have access to it. Often resolved with a support request.
- `EphemeralOSDiskNotSupported` and similar: capability-specific restrictions unrelated to quota or capacity. Not a signal of scarcity, just a feature gap for that combination.

If a SKU you need shows a restriction and you're not sure why, that's worth a support ticket before you build a design around that reality.

## Reading the quota check

The second half comes from `az vm list-usage`, compared against the `MIN_HEADROOM` threshold you set:

```bash
USAGE=$(az vm list-usage --location "$region" \
  --query "[?name.value=='$family']" -o json)

CURRENT=$(echo "$USAGE" | jq -r '.[0].currentValue // 0')
LIMIT=$(echo "$USAGE" | jq -r '.[0].limit // 0')
HEADROOM=$((LIMIT - CURRENT))
```

A `[FAIL]` here means your current quota limit, minus what's already in use, is below the headroom you asked the script to enforce. It does not mean Azure is out of capacity. It means you should either request a quota increase now, or lower your expectations for how much you can deploy in that region without one. See the blog post's section on requesting an increase, plus the [Increase VM-family vCPU quotas](https://learn.microsoft.com/en-us/azure/quotas/per-vm-quota-requests) and [Increase regional vCPU quotas](https://learn.microsoft.com/en-us/azure/quotas/regional-quota-requests) docs for the actual request flow.

Remember that Azure tracks Total Regional vCPU quota and per-family vCPU quota as separate limits. This script only checks the family-level quota you give it. If you're deploying a lot of a given family, make sure the regional total has room too, or you'll pass this check and still get denied.

## Extending Regions and/or Family

To add a new region or family, just add it to the `REGIONS` or `FAMILIES` list (via flag or environment variable, see the README). To find the exact family name Azure uses for quota purposes, run:

```bash
az vm list-usage --location eastus --query "[].name.value" --output table
```

That returns every quota name tracked in that region, including the `standard...Family` names this script expects.

## Spot quota

Spot vCPU quota is tracked separately from on-demand quota and isn't covered by this script. If any part of your workload uses spot instances, check that headroom separately. See [Increase spot vCPU family quotas](https://learn.microsoft.com/en-us/azure/quotas/spot-quota).

## Exit codes

- `0`: every family checked has at least `MIN_HEADROOM` vCPUs of quota room
- `1`: at least one family/region combination is below the threshold
- `2`: a precondition failed (missing `az`, missing `jq`, or not logged in)

Exit code 1 is the one you want your pipeline to fail on. Exit code 2 usually means the runner itself isn't set up correctly rather than anything about your Azure environment.
