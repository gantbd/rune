# DirectC0BootstrapEvidenceProfileV1 baseline observation v3

Status: **INFRASTRUCTURE HOLD after one A process invocation; B unattempted; no
build result authority**.

## Subject and observer

This attempt used fresh initially absent roots:

```text
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v2-a
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v2-b
```

It bound the same exact baseline/tool/registry/linker/SDK authority as v2 and the
MD-authorized DCTREE4 kind-02 symlink successor. Observer SHA-256 was
`5122d0f7700cb356c8a6bae4e8df33116a2e84ce41243ef73608368b64017774`;
DCTREE4 encoder SHA-256 was
`cd2d1d469a83332feb4455f1bc0235ad7563ee2e25816b3b0c582d55a2af8de1`.

No candidate, provisional source, overlay, prior target tree, seed attachment,
network, retry, platform/compiler change, or promotion entered the attempt.

## Pre-build identities

Both roots materialized identical complete inputs:

| Tree | Rows | Bytes | DCTREE4 SHA-256 |
| --- | ---: | ---: | --- |
| whole `input` | 2,891 | 388,037 | `716dfe419ade3a59deb658aaa162b1cb16a20b6a803f2ec6d391d9d985c08b1e` |
| baseline `input/work` | 487 | 47,497 | `5dc1dd64087d5f0ab298f0732c1e7bc17b042e4e3c86c642a68f1304f225c85c` |
| `input/toolchain` | 187 | 17,925 | `507427978dcfe326017d2044fa7b80f6de3085e581633132c7b790c8dfd82546` |
| `input/cargo-home` | 2,214 | 293,800 | `3bccd5ec69776d77fefafbbd4e12c1e0384b5a4ef4bd37d7bd6ba853d0ca4ff7` |

The 15 baseline symlinks were encoded non-following with canonical mode
`0000a000`, target size/digest, and U32-length-prefixed literal target bytes.

## First unavailable observation

Cargo A was invoked exactly once. Immediately after return, the zsh observer tried
to assign `$?` to local variable `status`, a reserved read-only zsh parameter. The
shell terminated with `run_build:22: read-only variable: status`; no
`cargo.status` was sealed. Exit status is unavailable and is not inferred.

Available nonauthorizing captures:

- stdout 0 bytes, SHA-256
  `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`;
- stderr 703 bytes, SHA-256
  `6f87b6f3b6236487443e87cf74dcf70c9063d253b20403a9c9dce996229f36f9`;
- diagnostic text reports offline resolution could not find `anstyle-wincon`; this
  is follow-up evidence only without sealed process status;
- output contained only `.rustc_info.json`, not a target result.

B was prepared but never invoked after the first unavailable observation.

## Accounting and cleanup

- A materialization consumed once; A Cargo invocation exactly one; status unavailable.
- B materialization consumed once; B Cargo invocation zero.
- No retry, DCCARGO4/DCBUILD4, target result, A/B equality, or promoted authority.

After the first evidence seal, the initial reverse-delete attempt correctly refused
the read-only input copies. Custody then changed only the two consumed disposable
root copies to owner-writable, deleted exactly those roots, and proved both paths
absent. No external authority or source bytes were modified. Neither root may be
reused.

## Required correction

A successor observer must replace reserved `status` with a task-specific exit-code
variable and qualify zero/nonzero exit, bounded captures, and cleanup using a
non-build synthetic self-test before any new baseline root is created.

## Nonclaims

No Cargo semantic verdict, target, output DCTREE4, reproducibility, candidate,
overlay, admission, promotion, production, or recursive SDK claim is made.
