# Sourced by a suite that mutates the tree in place (after `here` and `root` are set). The suite is run again from a private copy-on-write clone of the tree, so that its mutation and its restore
# touch the clone and never the working tree: a stopped run cannot leave a mutant behind or overwrite a later edit, and two runs do not share a build directory.
if [ -z "${RUNE_ISOLATED:-}" ]; then
  iso=$(mktemp -d)
  cp -cR "$root" "$iso/tree" 2>/dev/null || cp -R "$root" "$iso/tree"
  rel=${here#"$root"/}
  RUNE_ISOLATED=1 RUNE_ROOT="$iso/tree" sh "$iso/tree/$rel/$(basename "$0")" "$@"
  rc=$?
  rm -rf "$iso"
  exit $rc
fi
