#!/usr/bin/env bash
# Exact-revision source staging and opt-in local Apple acceptance build.
set -euo pipefail
usage() {
    echo "usage: bash native/scripts/prepare-apple-acceptance.sh --plan COMMIT" >&2
    echo "       bash native/scripts/prepare-apple-acceptance.sh --stage|--stage-proof|--build COMMIT NEW_DIRECTORY" >&2
    echo "       bash native/scripts/prepare-apple-acceptance.sh --verify-staged|--build-staged COMMIT NATIVE_TREE STAGED_DIRECTORY" >&2
    exit 2
}
[[ $# -ge 2 ]] || usage
mode=$1
pin=$2
[[ $pin =~ ^[a-f0-9]{40}$ ]] || { echo "Pass an exact 40-character commit." >&2; exit 2; }
case "$mode:$#" in
    --plan:2|--stage:3|--stage-proof:3|--build:3|--verify-staged:4|--build-staged:4) ;;
    *) usage ;;
esac
if [[ $mode == --build || $mode == --build-staged ]] && [[ $(uname -s) != Darwin ]]; then
    echo "Apple acceptance build requires macOS. No files created." >&2; exit 2
fi

# Reconstruct the Git tree from regular staged files using an isolated Git
# index. Never initialize Git in the source, consult user Git filters or
# accept source solely because its receipt repeats the expected commit.
verify_source() (
    local out=$1 tree=$2 scratch outer rebuilt
    [[ ! -L $out && ! -L $out/source && ! -L $out/source/native && ! -L $out/receipt &&
       -d $out/source/native && -f $out/receipt ]] || { echo "Invalid staged source." >&2; exit 2; }
    grep -qxF "commit=$pin" "$out/receipt"
    grep -qxF "native_tree=$tree" "$out/receipt"
    grep -qxF 'status=source-staged' "$out/receipt"
    scratch=$(mktemp -d "$out/.verify-native.XXXXXX")
    trap 'rm -rf -- "$scratch"' EXIT
    if [[ -n $(find "$out/source/native" \( -type l -o \! -type d -a \! -type f \) -print -quit) ]]; then
        echo "Staged native source includes a nonregular file." >&2; exit 2
    fi
    local -a isolated=(env -i PATH="$PATH" HOME="$scratch" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1)
    "${isolated[@]}" git -C "$scratch" init --quiet --bare
    exact_git() {
        "${isolated[@]}" git --git-dir="$scratch" --work-tree="$out/source" \
            -c core.bare=false -c core.autocrlf=false -c core.filemode=true -c core.attributesFile=/dev/null "$@"
    }
    exact_git add --force -- native
    outer=$(exact_git write-tree)
    rebuilt=$(exact_git rev-parse "$outer:native")
    [[ $rebuilt == "$tree" ]] || { echo "The staged files do not match the expected native tree." >&2; exit 2; }
)

if [[ $mode == --verify-staged || $mode == --build-staged ]]; then
    native_tree=$3
    [[ $native_tree =~ ^[a-f0-9]{40}$ ]] || usage
    [[ ! -L $4 ]] || { echo "Staged root must not be a symlink." >&2; exit 2; }
    out=$(cd "$4" && pwd -P)
    verify_source "$out" "$native_tree"
    echo "Verified native source tree $native_tree."
    if [[ $mode == --verify-staged ]]; then exit 0; fi
else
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
    # Only tracked source at the chosen revision, no ambient auth or assets.
    git -C "$repo" archive --format=tar "$pin" native LICENSE | tar -xf - -C "$out/source"
    printf 'commit=%s\nnative_tree=%s\nconfiguration=release\nstatus=source-staged\n' "$pin" "$native_tree" > "$out/receipt"
    if [[ $mode == --stage ]]; then exit 0; fi
    if [[ $mode == --stage-proof ]]; then
        upstream=522c6550e0181cd64bef41434d4a724f6037a105
        mkdir -m 700 "$out/proof"
        git -C "$repo" show "$upstream:docs/sharing.md" |
            grep '^tf:version=1;lat=67\.98178;' > "$out/proof/flight-code.txt"
        git -C "$repo" show "$upstream:examples/lofoten.json" > "$out/proof/lofoten.json"
        node "$out/source/native/scripts/export-local-atlas.mjs" en "$out/proof/atlas.json" "$repo"
        node "$out/source/native/scripts/make-apple-smoke-fixture.mjs" "$out/proof/smoke"
        verify_source "$out" "$native_tree"
        python3 "$out/source/native/scripts/accept-flight.py" proof "$out/proof"
        echo "Source proof staged. No private aircraft/scenery, credentials, build or GPU work included."
        exit 0
    fi
fi

for name in home tmp cache modules build toolchain build.log binary-sha256; do
    [[ ! -e $out/$name && ! -L $out/$name ]] || { echo "Build destination already has local outputs: $name." >&2; exit 2; }
done
products=(TailfinMetal TailfinReplay)
if [[ -f $out/source/native/Sources/TailfinStudio/main.swift ]]; then products+=(TailfinStudio); fi
mkdir -m 700 "$out/home" "$out/tmp" "$out/cache" "$out/modules"
run_swift() {
    /usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$out/home" \
        TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/modules" /usr/bin/xcrun --sdk macosx swift "$@"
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
