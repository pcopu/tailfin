#!/usr/bin/env bash
# Exact-revision source staging and opt-in local Apple acceptance build.
set -euo pipefail
usage() {
    echo "usage: bash native/scripts/prepare-apple-acceptance.sh --plan COMMIT" >&2
    echo "       bash native/scripts/prepare-apple-acceptance.sh --stage|--build COMMIT NEW_DIRECTORY" >&2
    exit 2
}
[[ $# == 2 || $# == 3 ]] || usage
mode=$1
pin=$2
[[ $pin =~ ^[a-f0-9]{40}$ ]] || { echo "Pass an exact 40-character local commit." >&2; exit 2; }
[[ ($mode == --plan && $# == 2) || (($mode == --stage || $mode == --build) && $# == 3) ]] || usage
if [[ $mode == --build && $(uname -s) != Darwin ]]; then
    echo "Apple acceptance build requires macOS. No files created." >&2; exit 2
fi
repo=$(git -C "$(dirname "$0")/../.." rev-parse --show-toplevel)
[[ $(git -C "$repo" cat-file -t "$pin") == commit ]] || { echo "Expected an exact commit object." >&2; exit 2; }
native_tree=$(git -C "$repo" rev-parse "$pin:native")
[[ $(git -C "$repo" cat-file -t "$native_tree") == tree ]]
git -C "$repo" cat-file -e "$pin:native/Package.swift"
products=(TailfinMetal TailfinReplay)
if git -C "$repo" cat-file -e "$pin:native/Sources/TailfinStudio/main.swift" 2>/dev/null; then
    products+=(TailfinStudio)
fi
printf 'commit=%s\nnative_tree=%s\nproducts=%s\nconfiguration=release\n' "$pin" "$native_tree" "${products[*]}"
if [[ $mode == --plan ]]; then exit 0; fi
out=$3
[[ ! -e $out && ! -L $out ]] || { echo "Output must be a new directory." >&2; exit 2; }
mkdir -m 700 -- "$out"
out=$(cd "$out" && pwd -P)
mkdir -m 700 "$out/source"
# This reads only tracked source at the chosen commit, never working files or
# ambient config. No network resolution, assets, or external providers.
git -C "$repo" archive --format=tar "$pin" native LICENSE | tar -xf - -C "$out/source"
printf 'commit=%s\nnative_tree=%s\nconfiguration=release\nstatus=source-staged\n' "$pin" "$native_tree" > "$out/receipt"
[[ $mode == --build ]] || exit 0
mkdir -m 700 "$out/home" "$out/tmp" "$out/cache" "$out/modules"
run_swift() {
    /usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$out/home"         TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/modules"         /usr/bin/xcrun --sdk macosx swift "$@"
}
run_swift --version > "$out/toolchain"
args=(build --package-path "$out/source/native" --scratch-path "$out/build" --cache-path "$out/cache"
      --disable-dependency-cache --disable-automatic-resolution --skip-update --manifest-cache local -c release -j 2)
run_swift "${args[@]}" > "$out/build.log" 2>&1
bin=$(run_swift "${args[@]}" --show-bin-path)
for product in "${products[@]}"; do
    [[ -f "$bin/$product" && -x "$bin/$product" ]]
    /usr/bin/shasum -a 256 "$bin/$product"
done > "$out/binary-sha256"
printf 'status=compiled-not-run\nbinary_directory=%s\n' "$bin" >> "$out/receipt"
printf 'Build complete. No app or GPU check was run. See %s\n' "$out/receipt"
