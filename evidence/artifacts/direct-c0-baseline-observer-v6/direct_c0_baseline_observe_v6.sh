#!/bin/zsh
set -euo pipefail

RUNE_REPO=/Users/brian/Workspace/github.com/gantbd/rune
BASELINE=389954d2b61696fbc1551237abe2e8f84f39f3ba
SOURCE_TOOLCHAIN=/Users/brian/.rustup/toolchains/1.95.0-aarch64-apple-darwin
SOURCE_REGISTRY=/Users/brian/.cargo/registry
REGISTRY_ID=index.crates.io-1949cf8c6b5b557f
ENCODER=/private/tmp/direct_c0_dctree4_encoder_v1.rb
SDK_ROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
LINKER=/Library/Developer/CommandLineTools/usr/bin/clang
CAPTURE_MAX=1048576

AUTHORITY=/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-authority
AUTHORITY_EVIDENCE=/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-authority-evidence
ROOT_A=/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-a
ROOT_B=/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-b

ARCHIVE_PACKAGES=(
  anstream-1.0.0 anstyle-1.0.14 anstyle-parse-1.0.0 anstyle-query-1.1.5
  block-buffer-0.10.4 cfg-if-1.0.4 clap-4.6.6 clap_builder-4.6.6
  clap_derive-4.6.4 clap_lex-1.1.0 colorchoice-1.0.5 cpufeatures-0.2.17
  crypto-common-0.1.7 digest-0.10.7 generic-array-0.14.7 heck-0.5.0
  is_terminal_polyfill-1.70.2 itoa-1.0.18 lexpr-0.2.7 lexpr-macros-0.2.2
  libc-0.2.189 memchr-2.8.3 prettyplease-0.2.37 proc-macro2-1.0.107
  quote-1.0.47 ryu-1.0.23 serde-1.0.229 serde_core-1.0.229
  serde_derive-1.0.229 serde_json-1.0.151 sha2-0.10.9 strsim-0.11.1
  syn-2.0.119 syn-3.0.3 typenum-1.20.1 unicode-ident-1.0.24
  utf8parse-0.2.2 version_check-0.9.5 zmij-1.0.23
)

INDEX_PACKAGES=(
  $ARCHIVE_PACKAGES
  anstyle-wincon-3.0.11 once_cell_polyfill-1.70.2 windows-link-0.2.1
  windows-sys-0.61.2
)

self_test() {
  local self_authority=/private/tmp/direct-c0-baseline-observer-v6-self-authority
  local self_a=/private/tmp/direct-c0-baseline-observer-v6-self-a
  local self_b=/private/tmp/direct-c0-baseline-observer-v6-self-b
  local self_evidence=/private/tmp/direct-c0-baseline-observer-v6-self-evidence
  for path in $self_authority $self_a $self_b $self_evidence; do
    [[ ! -e "$path" ]] || { print -u2 "self-test-path-reuse-refused $path"; exit 80; }
  done
  /bin/mkdir -m 700 "$self_authority"
  /usr/bin/printf 'shared-authority-v6\n' > "$self_authority/marker"
  local before=$(/usr/bin/shasum -a 256 "$self_authority/marker" | /usr/bin/cut -d' ' -f1)
  /bin/chmod -R a-w "$self_authority"
  check_regular "$self_authority" marker 444 20 "$before" || exit 85
  check_regular "$self_authority" marker 444 20 0000000000000000000000000000000000000000000000000000000000000000 && exit 86
  [[ ! -e "$self_a" && ! -e "$self_b" ]] || exit 87
  /bin/mkdir -m 700 "$self_evidence"
  /usr/bin/ruby --disable-gems "$ENCODER" "$self_authority" \
    "$self_evidence/one.dctree4" "$self_evidence/one.rows.tsv" > /dev/null
  /usr/bin/ruby --disable-gems "$ENCODER" "$self_authority" \
    "$self_evidence/two.dctree4" "$self_evidence/two.rows.tsv" > /dev/null
  /usr/bin/cmp -s "$self_evidence/one.dctree4" "$self_evidence/two.dctree4" || exit 88
  /bin/mkdir -m 700 "$self_a" "$self_b"

  local root expected task_exit_code stdout_size stderr_size
  for root expected in "$self_a" 0 "$self_b" 7; do
    /bin/mkdir -p "$root/evidence"
    set +e
    /usr/bin/env -i SHARED="$self_authority" EXPECT="$expected" \
      /bin/sh -c 'test -r "$SHARED/marker" || exit 70; printf "shared=%s\n" "$(cat "$SHARED/marker")"; printf "expected=%s\n" "$EXPECT" >&2; exit "$EXPECT"' \
      > "$root/evidence/stdout" 2> "$root/evidence/stderr"
    task_exit_code=$?
    set -e
    [[ $task_exit_code == $expected ]] || {
      print -u2 "self-test-exit-capture-failed expected=$expected actual=$task_exit_code"; exit 81
    }
    stdout_size=$(/usr/bin/stat -f %z "$root/evidence/stdout")
    stderr_size=$(/usr/bin/stat -f %z "$root/evidence/stderr")
    [[ $stdout_size -le $CAPTURE_MAX && $stderr_size -le $CAPTURE_MAX ]] || exit 82
  done

  local after=$(/usr/bin/shasum -a 256 "$self_authority/marker" | /usr/bin/cut -d' ' -f1)
  [[ $before == $after ]] || { print -u2 shared-authority-mutated; exit 83; }
  print -r -- "SELF_TEST_PASS zero=0 seven=7 shared_before=$before shared_after=$after"
  /bin/chmod -R u+w "$self_authority" "$self_a" "$self_b" "$self_evidence"
  /bin/rm -rf -- "$self_authority" "$self_a" "$self_b" "$self_evidence"
  for path in $self_authority $self_a $self_b $self_evidence; do
    [[ ! -e "$path" ]] || { print -u2 "self-test-cleanup-failed $path"; exit 84; }
  done
  print -r -- SELF_TEST_CLEANUP_PASS
}

copy_index_row() {
  local spec=$1
  local name=${spec%-*}
  local index_source relative index_target
  index_source=$(/usr/bin/find "$SOURCE_REGISTRY/index/$REGISTRY_ID/.cache" -type f -name "$name" -print)
  [[ $(print -r -- "$index_source" | /usr/bin/wc -l | /usr/bin/tr -d ' ') == 1 ]] || {
    print -u2 "index-entry-count $spec $index_source"; exit 92
  }
  relative=${index_source#"$SOURCE_REGISTRY/index/$REGISTRY_ID/.cache/"}
  index_target="$AUTHORITY/cargo-home/registry/index/$REGISTRY_ID/.cache/$relative"
  /bin/mkdir -p "${index_target:h}"
  /bin/cp -X -p "$index_source" "$index_target"
}

materialize_authority() {
  [[ ! -e "$AUTHORITY" && ! -e "$AUTHORITY_EVIDENCE" ]] || {
    print -u2 authority-reuse-refused; exit 90
  }
  /bin/mkdir -m 700 "$AUTHORITY"
  /bin/mkdir -m 700 "$AUTHORITY_EVIDENCE"
  /bin/mkdir -p "$AUTHORITY/toolchain" \
    "$AUTHORITY/cargo-home/registry/cache/$REGISTRY_ID" \
    "$AUTHORITY/cargo-home/registry/src/$REGISTRY_ID" \
    "$AUTHORITY/cargo-home/registry/index/$REGISTRY_ID/.cache"
  /bin/cp -R -X -p "$SOURCE_TOOLCHAIN/." "$AUTHORITY/toolchain/"
  /bin/cp -X -p "$SOURCE_REGISTRY/index/$REGISTRY_ID/config.json" \
    "$AUTHORITY/cargo-home/registry/index/$REGISTRY_ID/config.json"

  local spec
  for spec in $INDEX_PACKAGES; do
    copy_index_row "$spec"
  done
  for spec in $ARCHIVE_PACKAGES; do
    /bin/cp -X -p "$SOURCE_REGISTRY/cache/$REGISTRY_ID/$spec.crate" \
      "$AUTHORITY/cargo-home/registry/cache/$REGISTRY_ID/$spec.crate"
    /bin/cp -R -X -p "$SOURCE_REGISTRY/src/$REGISTRY_ID/$spec" \
      "$AUTHORITY/cargo-home/registry/src/$REGISTRY_ID/$spec"
  done
  /usr/bin/touch "$AUTHORITY/cargo-home/.package-cache" \
    "$AUTHORITY/cargo-home/.package-cache-mutate"

  /bin/chmod -R a-w "$AUTHORITY"
  /usr/bin/ruby --disable-gems "$ENCODER" "$AUTHORITY/toolchain" \
    "$AUTHORITY_EVIDENCE/toolchain.dctree4" "$AUTHORITY_EVIDENCE/toolchain.rows.tsv" \
    > "$AUTHORITY_EVIDENCE/toolchain.dctree4.summary"
  /usr/bin/ruby --disable-gems "$ENCODER" "$AUTHORITY/cargo-home" \
    "$AUTHORITY_EVIDENCE/cargo-home.dctree4" "$AUTHORITY_EVIDENCE/cargo-home.rows.tsv" \
    > "$AUTHORITY_EVIDENCE/cargo-home.dctree4.summary"
  /usr/bin/ruby --disable-gems "$ENCODER" "$AUTHORITY" \
    "$AUTHORITY_EVIDENCE/authority.dctree4" "$AUTHORITY_EVIDENCE/authority.rows.tsv" \
    > "$AUTHORITY_EVIDENCE/authority.dctree4.summary"
}

check_regular() {
  local base=$1
  local relative=$2
  local expected_mode=$3
  local expected_size=$4
  local expected_digest=$5
  local path="$base/$relative"
  [[ -f "$path" && ! -L "$path" ]] || return 1
  [[ $(/usr/bin/stat -f %OLp "$path") == $expected_mode ]] || return 1
  [[ $(/usr/bin/stat -f %z "$path") == $expected_size ]] || return 1
  [[ $(/usr/bin/shasum -a 256 "$path" | /usr/bin/cut -d' ' -f1) == $expected_digest ]] || return 1
}

validate_regular() {
  local relative=$1
  local expected_mode=$2
  local expected_size=$3
  local expected_digest=$4
  check_regular "$AUTHORITY" "$relative" "$expected_mode" "$expected_size" "$expected_digest" || {
    print -u2 "authority-constituent $relative"; exit 93
  }
}

validate_authority() {
  validate_regular toolchain/bin/cargo 555 31232696 c512bff73c86143b557463f021d0c3d5b0490d97d65040ba59ea2b3427784758
  validate_regular toolchain/bin/rustc 555 412504 b829b733131d4e1673eeebd1f34d06ae1e9ff4977b051313cf42e2a9e79ecf1c
  validate_regular toolchain/bin/rustfmt 555 4476008 2462eda2ece5926a3b09538850c6c21ffd9100c3bc4573093c9e9b0f60785c6f
  validate_regular toolchain/lib/librustc_driver-eea6b8737cd03a8e.dylib 444 203876200 d41766d9ed6e9c7959eeb7678b9a6bb301f70948664cd39a8a0d2d83ad23d54e
  local toolchain_digest=$(/usr/bin/shasum -a 256 "$AUTHORITY_EVIDENCE/toolchain.dctree4" | /usr/bin/cut -d' ' -f1)
  local cargo_home_digest=$(/usr/bin/shasum -a 256 "$AUTHORITY_EVIDENCE/cargo-home.dctree4" | /usr/bin/cut -d' ' -f1)
  local authority_digest=$(/usr/bin/shasum -a 256 "$AUTHORITY_EVIDENCE/authority.dctree4" | /usr/bin/cut -d' ' -f1)
  print -r -- "$toolchain_digest" > "$AUTHORITY_EVIDENCE/toolchain.identity"
  print -r -- "$cargo_home_digest" > "$AUTHORITY_EVIDENCE/cargo-home.identity"
  print -r -- "$authority_digest" > "$AUTHORITY_EVIDENCE/authority.identity"
  [[ -z $(/usr/bin/find "$AUTHORITY" -perm +0222 -print -quit) ]] || {
    print -u2 authority-mutable; exit 99
  }
}

prepare_root() {
  local root=$1
  [[ ! -e "$root" ]] || { print -u2 "run-root-reuse-refused $root"; exit 91; }
  /bin/mkdir -m 700 "$root"
  /bin/mkdir -p "$root/input/work" "$root/scratch/tmp" "$root/scratch/home" \
    "$root/output/build" "$root/evidence"
  (cd "$RUNE_REPO" && /usr/bin/git archive "$BASELINE" | /usr/bin/tar -x -C "$root/input/work")
  /bin/chmod -R a-w "$root/input"
  /usr/bin/ruby --disable-gems "$ENCODER" "$root/input/work" \
    "$root/evidence/work.dctree4" "$root/evidence/work.rows.tsv" \
    > "$root/evidence/work.dctree4.summary"
}

run_build() {
  local root=$1
  local label=$2
  cd "$root"
  set +e
  /usr/bin/env -i \
    CARGO_HOME="$AUTHORITY/cargo-home" \
    HOME="$root/scratch/home" \
    TMPDIR="$root/scratch/tmp" \
    RUSTC="$AUTHORITY/toolchain/bin/rustc" \
    CARGO_NET_OFFLINE=true \
    SOURCE_DATE_EPOCH=0 \
    TZ=UTC \
    LC_ALL=C \
    LANG=C \
    SDKROOT="$SDK_ROOT" \
    CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER="$LINKER" \
    "$AUTHORITY/toolchain/bin/cargo" build --frozen --offline --release \
      --target aarch64-apple-darwin \
      --manifest-path input/work/src/rust/Cargo.toml \
      --package smith --bin smith --target-dir output/build \
      > evidence/cargo.stdout 2> evidence/cargo.stderr
  local task_exit_code=$?
  set -e
  print -r -- "$task_exit_code" > evidence/cargo.status
  local stdout_size=$(/usr/bin/stat -f %z evidence/cargo.stdout)
  local stderr_size=$(/usr/bin/stat -f %z evidence/cargo.stderr)
  print -r -- "$stdout_size" > evidence/cargo.stdout.size
  print -r -- "$stderr_size" > evidence/cargo.stderr.size
  /usr/bin/shasum -a 256 evidence/cargo.stdout > evidence/cargo.stdout.sha256
  /usr/bin/shasum -a 256 evidence/cargo.stderr > evidence/cargo.stderr.sha256
  /usr/bin/ruby --disable-gems "$ENCODER" output/build \
    evidence/output.dctree4 evidence/output.rows.tsv \
    > evidence/output.dctree4.summary
  [[ $stdout_size -le $CAPTURE_MAX && $stderr_size -le $CAPTURE_MAX ]] || {
    print -u2 "$label-capture-overflow stdout=$stdout_size stderr=$stderr_size"; return 95
  }
  [[ $task_exit_code == 0 ]] || print -u2 "$label-build-status=$task_exit_code"
}

case ${1:-} in
  --self-test)
    self_test
    ;;
  --run)
    [[ ! -e "$AUTHORITY" && ! -e "$AUTHORITY_EVIDENCE" && ! -e "$ROOT_A" && ! -e "$ROOT_B" ]] || {
      print -u2 v6-path-reuse-refused; exit 89
    }
    materialize_authority
    validate_authority
    prepare_root "$ROOT_A"
    prepare_root "$ROOT_B"
    run_build "$ROOT_A" A
    run_build "$ROOT_B" B
    ;;
  *)
    print -u2 'usage: observer {--self-test|--run}'
    exit 79
    ;;
esac
