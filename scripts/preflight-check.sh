#!/usr/bin/env bash
#
# preflight-check.sh
#
# Author: Shannon Eldridge-Kuehn
# https://wrongroadsworthtaking.com
#
# Checks SKU availability AND vCPU quota headroom together for a set of
# region / VM-family combinations, before you ever attempt a deployment.
#
# A vCPU quota increase does not mean Azure has physical hardware waiting
# for you. This script checks both gates at once: whether the SKU is even
# offered (and zone-restricted) in a region, and whether your subscription
# has enough quota headroom to actually use it. Wire it into a pipeline as
# a pre-deployment gate instead of running it manually after something's
# already broken.
#
# Companion script for:
# https://wrongroadsworthtaking.com/post/boxed-in-working-with-azure-s-region-constraints-instead-of-getting-surprised-by-them/
#
# Usage:
#   ./preflight-check.sh
#   ./preflight-check.sh --regions eastus,westus3 --families standardDDSv5Family --min-headroom 16
#
# Exit codes:
#   0  everything checked passed
#   1  one or more families are below the minimum headroom threshold
#   2  az CLI or jq is missing, or you're not logged in
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Defaults. Override with flags or environment variables. See docs/usage.md
# for the full list of options and how the checks work.
# ---------------------------------------------------------------------------
REGIONS_DEFAULT="eastus,eastus2,westus3,southcentralus"
FAMILIES_DEFAULT="standardDDSv5Family,standardNCASv3_T4Family"
VM_SIZE_PREFIX_DEFAULT="Standard_D"
MIN_HEADROOM_DEFAULT=8

REGIONS_CSV="${REGIONS:-$REGIONS_DEFAULT}"
FAMILIES_CSV="${FAMILIES:-$FAMILIES_DEFAULT}"
VM_SIZE_PREFIX="${VM_SIZE_PREFIX:-$VM_SIZE_PREFIX_DEFAULT}"
MIN_HEADROOM="${MIN_HEADROOM:-$MIN_HEADROOM_DEFAULT}"

usage() {
  cat <<EOF
Usage: $0 [--regions r1,r2,...] [--families f1,f2,...] [--vm-size-prefix Standard_D] [--min-headroom N]

Options:
  --regions          Comma-separated Azure regions to check (default: $REGIONS_DEFAULT)
  --families         Comma-separated VM-family quota names to check (default: $FAMILIES_DEFAULT)
  --vm-size-prefix   Size prefix used for the SKU availability check (default: $VM_SIZE_PREFIX_DEFAULT)
  --min-headroom     Minimum vCPU headroom to consider a family "safe" (default: $MIN_HEADROOM_DEFAULT)
  -h, --help         Show this help text

Environment variables REGIONS, FAMILIES, VM_SIZE_PREFIX, and MIN_HEADROOM work the same as the flags above.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --regions) REGIONS_CSV="$2"; shift 2 ;;
    --families) FAMILIES_CSV="$2"; shift 2 ;;
    --vm-size-prefix) VM_SIZE_PREFIX="$2"; shift 2 ;;
    --min-headroom) MIN_HEADROOM="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

# ---------------------------------------------------------------------------
# Preconditions
# ---------------------------------------------------------------------------
command -v az >/dev/null 2>&1 || { echo "az CLI not found. Install it first: https://learn.microsoft.com/en-us/cli/azure/install-azure-cli" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "jq not found. Install it first (e.g. apt install jq, brew install jq)." >&2; exit 2; }
az account show >/dev/null 2>&1 || { echo "Not logged in to Azure CLI. Run 'az login' first." >&2; exit 2; }

IFS=',' read -r -a REGIONS <<< "$REGIONS_CSV"
IFS=',' read -r -a FAMILIES <<< "$FAMILIES_CSV"

FAILED=0

for region in "${REGIONS[@]}"; do
  echo "== Region: $region =="

  # 1. Is the SKU even offered here, and is it zone-restricted?
  az vm list-skus \
    --location "$region" \
    --size "$VM_SIZE_PREFIX" \
    --all \
    --query "[?resourceType=='virtualMachines'].{name:name, zones:locationInfo[0].zones, restrictions:restrictions[0].reasonCode}" \
    --output table

  # 2. Do you have quota headroom in each family that matters?
  for family in "${FAMILIES[@]}"; do
    USAGE=$(az vm list-usage --location "$region" \
      --query "[?name.value=='$family']" -o json)

    CURRENT=$(echo "$USAGE" | jq -r '.[0].currentValue // 0')
    LIMIT=$(echo "$USAGE" | jq -r '.[0].limit // 0')
    HEADROOM=$((LIMIT - CURRENT))

    if [ "$HEADROOM" -lt "$MIN_HEADROOM" ]; then
      echo "  [FAIL] $family in $region: only $HEADROOM vCPU headroom (limit $LIMIT, used $CURRENT)"
      FAILED=1
    else
      echo "  [OK]   $family in $region: $HEADROOM vCPU headroom"
    fi
  done
done

exit $FAILED
