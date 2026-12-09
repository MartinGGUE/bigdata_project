#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || $1 != s3://* ]]; then
  printf "Usage: %s s3://BUCKET/google-play\n" "$0" >&2
  exit 2
fi

s3_root=${1%/}
namespace=${HOP_NAMESPACE:-$(cat /var/run/secrets/kubernetes.io/serviceaccount/namespace)}
deployment=${HOP_DEPLOYMENT:-hop-web}
profile=${AWS_PROFILE:-default}
hop_home=/usr/local/tomcat/webapps/ROOT
project_home=/home/hop/hop-project
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/google-play-hop.XXXXXXXX")
run_id=$(date -u +%Y%m%dT%H%M%SZ)-${work##*.}
destination="$s3_root/silver/hop/$run_id"
pod=$(kubectl -n "$namespace" get pods -l "app.kubernetes.io/name=$deployment" --field-selector=status.phase=Running -o jsonpath='{.items[0].metadata.name}')
if [[ -z $pod ]]; then
  printf "No running pod for %s in %s\n" "$deployment" "$namespace" >&2
  exit 1
fi
pod_dir="$project_home/.google-play-$run_id"
hop_exec() { kubectl -n "$namespace" exec "$pod" "$@"; }
s3() { aws --profile "$profile" s3 "$@"; }

printf "Onyxia namespace: %s | Pod: %s | Date: %s\n" "$namespace" "$pod" "$(TZ=Europe/Paris date '+%F %T %Z')"
printf "Local execution files: %s\n" "$work"
s3 cp "$s3_root/raw/googleplaystore.csv" "$work/googleplaystore.csv" --only-show-errors
hop_exec -- mkdir "$pod_dir"
hop_exec -i -- sh -c 'cat > "$1"' _ "$pod_dir/googleplaystore.csv" < "$work/googleplaystore.csv"
hop_exec -i -- sh -c 'cat > "$1"' _ "$pod_dir/clean-google-play.hpl" < "$script_dir/clean-google-play.hpl"
hop_exec -- "$hop_home/hop-run.sh" --project=hop-project --runconfig=local \
  --file="$pod_dir/clean-google-play.hpl" \
  --parameters="INPUT_CSV=$pod_dir/googleplaystore.csv,OUTPUT_DIR=$pod_dir" --level=Basic \
  2>&1 | tee "$work/hop.log"

for file in apps.csv rejected.csv; do
  hop_exec -- cat "$pod_dir/$file" > "$work/$file"
done

python3 - "$work" <<'PY'
import csv
import sys
from collections import Counter
from pathlib import Path

work = Path(sys.argv[1])
with (work / "googleplaystore.csv").open(encoding="utf-8", newline="") as handle:
    source = csv.reader(handle)
    next(source)
    total = sum(1 for row in source if row)
with (work / "apps.csv").open(encoding="utf-8", newline="") as handle:
    apps = list(csv.DictReader(handle))
with (work / "rejected.csv").open(encoding="utf-8", newline="") as handle:
    rejected = list(csv.DictReader(handle))
if not apps or total != len(apps) + len(rejected):
    raise SystemExit(f"Row accounting failed: {total} source, {len(apps)} clean, {len(rejected)} rejected")
source_rows = {row["source_row"] for row in apps + rejected}
if "" in source_rows or None in source_rows or len(source_rows) != total:
    raise SystemExit("Source row numbers are missing or duplicated")
for row in apps:
    rating = float(row["rating"])
    price = float(row["price_usd"])
    if not (1 <= rating <= 5 and price >= 0 and row["app_type"] == ("Free" if price == 0 else "Paid")):
        raise SystemExit(f"Unexpected clean row: {row}")
print(f"Raw: {total}; clean: {len(apps)}; rejected: {len(rejected)}")
for reason, count in sorted(Counter(row["quality_status"] for row in rejected).items()):
    print(f"  {reason}: {count}")
PY

for file in apps.csv rejected.csv; do
  s3 cp "$work/$file" "$destination/$file" --only-show-errors
  local_hash=$(sha256sum "$work/$file" | cut -d' ' -f1)
  remote_hash=$(s3 cp "$destination/$file" - --only-show-errors | sha256sum | cut -d' ' -f1)
  test "$local_hash" = "$remote_hash"
  printf "Verified %s/%s (SHA-256 %s)\n" "$destination" "$file" "$remote_hash"
done
printf "Execution completed at %s\n" "$(TZ=Europe/Paris date '+%F %T %Z')"
