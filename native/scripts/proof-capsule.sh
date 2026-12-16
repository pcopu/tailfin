#!/usr/bin/env bash
# Exercise source handoff without running Apple or copying real flight inputs.
set -euo pipefail
repo=$(git -C "$(dirname "$0")/../.." rev-parse --show-toplevel)
commit=${1:-$(git -C "$repo" rev-parse HEAD)}
tree=$(git -C "$repo" rev-parse "$commit:native")
python=$(command -v python3)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
work=$scratch/capsule
bash "$repo/native/scripts/prepare-apple-acceptance.sh" --stage-proof "$commit" "$work"
script=$work/source/native/scripts/prepare-apple-acceptance.sh
check=$work/source/native/scripts/accept-flight.py
[[ ! -e "$work/source/.git" && ! -e "$work/build" ]]
[[ $(find "$work/proof" -type f | wc -l | tr -d ' ') == 6 ]]
bash "$script" --verify-staged "$commit" "$tree" "$work"
env PATH=/nonexistent "$python" "$check" proof "$work/proof"
expect_refusal() {
    if "$@" >"$scratch/unexpected" 2>&1; then
        cat "$scratch/unexpected" >&2
        echo "Expected refusal: $*" >&2
        exit 1
    fi
}
expect_refusal bash "$script" --verify-staged "$commit" "0000000000000000000000000000000000000000" "$work"
cp "$work/source/native/Package.swift" "$scratch/original"
printf '\n' >> "$work/source/native/Package.swift"
expect_refusal bash "$script" --verify-staged "$commit" "$tree" "$work"
cp "$scratch/original" "$work/source/native/Package.swift"
bash "$script" --verify-staged "$commit" "$tree" "$work"
cp "$work/proof/atlas.json" "$scratch/atlas"
printf '\n' >> "$work/proof/atlas.json"
expect_refusal "$python" "$check" proof "$work/proof"
cp "$scratch/atlas" "$work/proof/atlas.json"
"$python" "$check" proof "$work/proof"
if [[ $(uname -s) != Darwin ]]; then
    expect_refusal bash "$script" --build-staged "$commit" "$tree" "$work"
    [[ ! -e "$work/build" && ! -e "$work/toolchain" ]]
fi
echo "Source proof capsule: no checkout required after staging; changed source and changed corpus both refused; no Apple build or GPU work."
