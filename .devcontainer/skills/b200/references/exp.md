
# Experiment trees on a shared GPU host

Host parameters (b200 defaults; `R`, `LOCK`, `HOLD_PID` are defined in SKILL.md; override per host, never hard-code elsewhere):

| Var | Default |
|---|---|
| `HOST` | `b200` |
| `R` (root, one filesystem) | `/NHNHOME/WORKSPACE/26motir001_F` |
| `E` (experiment home) | `$R/exp` |
| `LOCK` (GPU lock) | `$R/.b200-gpu.lock` |
| `OUT` (outputs, caches, logs) | `/NHNHOME/sweeps` |
| `HOLD_PID` (VRAM hold) | `$R/.vram-hold.pid` |

Co-tenant pause, VRAM hold, watch, copy back and restore: `run.md`. This reference covers trees and the queue. Never touch co-tenants, the VRAM hold (pid file or process), the lock file, a running chain's job, or a tree you did not create in this session. Keep ssh output in a subagent (balanced model, not the cheapest: the queue is shared); it returns ≤10 lines.

## Project config (`.exp/`)

Find the nearest dir with `.exp/project.md` + `.exp/hooks.sh`, walking up from the cwd (subproject root first, then repo root), or use the path the user names. Read `project.md` before acting; it overrides the generic steps where it is more specific. If no `.exp/` exists, create one with the user (template: the hook interface below; start from facts found in the repo's launchers and build scripts) before creating trees.

`project.md` declares: base-tree naming and where bases live; copy excludes and why; post-create regenerate/verify commands; launcher template, location and rename rules; build/receipt check; which overlays force a rebuild and the rebuild command; run-dir and exit-file conventions; known shared dependencies outside the tree; required flags or gotchas.

`hooks.sh` is sourced before `exp.sh` on the host. All entries optional:

| Name | Meaning |
|---|---|
| `R E LOCK HOLD_PID` | host overrides |
| `EXCLUDES=()` | rsync excludes for create (`__pycache__/` always added) |
| `NOT_SHARED_EXCLUDES=()`, `LINK_EXCLUDES=()` | `find -path` patterns hidden from verify's lists |
| `LAUNCHER_DIR`, `LEFTOVER_RE` | launcher dir inside a base tree; extra regex that must not remain in new launchers |
| `hook_base_check BASE` | fail if BASE is not a finished tree |
| `hook_post_create TREE` | regenerate what was excluded |
| `hook_verify TREE ARGS...` | project checks (cwd = TREE), e.g. views, build receipts |
| `hook_live_runs` | print live runs for `status` |

Helper (nothing installed on the host):

```bash
X=~/.claude/skills/b200/exp.sh; P=<proj>/.exp/hooks.sh
cat $P $X | ssh $HOST bash -s -- <create|launchers|verify|status> ARGS
```

## Concepts and layout

```
$E/<name>/tree/       hardlinked copy of a base tree (code + data + venv + build)
$E/<name>/exp.json    manifest: name, base, created, copy_secs (+ commit, overlays, flags)
$E/<name>/*.sh        launchers, outside the tree
$E/INDEX.tsv          one line per launched experiment, plus result lines
$OUT/<tag>/           outputs; <tag>.queue.log/.queue.exit next to them; exp/ archive
```

Why hardlinks (`rsync -a --link-dest`), not symlinks to a shared dir: every path stays tree-local, so path-comparing checks and relative hashes behave as in a full copy, at a fraction of time and disk. The cost: **in-place writes leak into every tree sharing the inode**, including running ones.

## 1. Create

`create <name> <base>`. The base may be running (it is only read), but must be a built tree on the same filesystem as `$E` (across filesystems `--link-dest` silently full-copies; the helper refuses).

**Self-referencing paths.** Anything in the base holding absolute paths into the base itself (symlinks into the tree, generated views, caches with absolute paths) must be excluded and regenerated (`hook_post_create`/`hook_verify`), or it silently points at the base.

**Hidden shared dependencies.** A tree may depend on files outside itself: editable installs and `.pth` files (`pip show -f`, `site-packages/*.pth`, `__editable__*finder.py`), console-script shebangs, RPATH/RUNPATH (`readelf -d`), symlinks leaving the tree, receipts hashing absolute paths. Find them before the first tree of a project, record them in `project.md`, and never delete or modify them.

**Overlays.** Export code locally, always dry-run first; its output is the diff vs the tree:

```bash
S=<scratchpad>/exp-<name>; mkdir -p $S   # git archive <commit> <paths> | tar -x -C $S, or rsync -R <paths> $S/
rsync -rlcn --out-format=%n $S/ $HOST:$E/<name>/tree/ | grep -v '/$'   # review this list
rsync -rlc --files-from=<reviewed list> $S/ $HOST:$E/<name>/tree/
```

Use only `-rlc`: never `--inplace`, `-p`, `-t`, `-a`, or `cp` onto an existing file. Record the commit (or `worktree@<sha>+dirty`) and the list in `exp.json` by writing a new file with `jq`/python (`exp.json.new`), then `mv`. Build or receipt hashes may cover overlaid files: check `project.md`'s rebuild rules; break links on a dir before rebuilding it (`cp -a d d.new && rm -rf d && mv d.new d`).

## 2. Write rules (hardlinked trees)

- Safe (new inode): rsync without `--inplace`, `sed -i`, `mv`, `cp -a dir new && rm -rf dir && mv new dir`, atomic-replace writers (e.g. Python bytecode), tools that create new dirs.
- Unsafe on existing tree files: `cp src existing`, `>`/`>>`, `tee`, `open(p,'w')`/`write_text`, editors, `chmod`/`touch` (shared metadata), `pip`/`uv pip install` into the tree venv, any build tool that rewrites in place. Fix: `rm` first, or write elsewhere and `mv`; copy a venv/build dir to a new dir before changing it.
- Logs, run dirs and caches go to `$OUT/<tag>` only.

## 3. Launchers

`launchers <name> <old-tree> <old-tag> <new-tag>` copies `<old_tag>_*.sh` from `<old-tree>/$LAUNCHER_DIR` into `$E/<name>/`, rewriting the launcher dir → `$E/<name>`, the old tree path and `$R/<old tree basename>` → the new tree, the old tag (`-` and `_` forms) → new. Fails on leftover refs. Then edit flags with `sed -i`; apply `project.md`'s env and flag rules.

## 4. Verify (before every launch)

`verify <name> [args]` runs `hook_verify`, then lists absolute links leaving the tree and files not shared with the base. Required: every project check passes, the not-shared list equals your overlay list, and the links list holds only what `project.md` expects. Nothing extra.

## 5. Queue: append and reorder

`status` shows the lock holder (RUNNING) and waiting `flock`s, each chain's items in order, live runs and VRAM-hold liveness. `flock` waiters are **not FIFO**: keep at most one waiting chain, with the order inside it.

Append when no chain is waiting:

```bash
ssh $HOST 'H=<E>/<name>; t=<tag>; cd $H &&
setsid nohup bash -c "flock <LOCK> bash <launcher> >> <OUT>/$t.queue.log 2>&1; echo \$? > <OUT>/$t.queue.exit" < /dev/null > /dev/null 2>&1 & echo chain $!'
```

`$!` is the setsid wrapper, not the chain: take the chain and flock pids from `status`, in a separate ssh call (a combined call can hang on the detached stdout).

Several items: one `bash -c` with `cd $H1 && flock … ; echo … ; cd $H2 && flock … ; echo …`.

Reorder (or append when a chain is already waiting):
1. From `status`, note each chain pid and its `flock` child's state.
2. `kill -9 <chain bash pid>` only. If its `flock` is **waiting**, also `kill <that flock pid>` (otherwise it takes the lock later and runs anyway). If it is **RUNNING**, leave the flock and the job alone. Never kill a process group: `setsid` put the running job in the chain's group.
3. Start one new chain with the remaining items in the new order.
4. `status` again: same running pid, exactly one waiting flock, expected order. The killed chain's `queue.exit` for the running item won't be written; the job's own exit files still are.

## 6. Record

At launch: `mkdir -p $OUT/<tag>/exp && cp $E/<name>/exp.json $E/<name>/*.sh $OUT/<tag>/exp/`, then append `date | name | tag | base|commit/overlays | flags delta vs base` (tab-separated) to `$E/INDEX.tsv` with `>>` (INDEX is not in any tree). After the run, read the exit files and last metrics (`project.md`), append a result line, and report in ≤6 lines.

## 7. Clean up (archive, then delete)

1. Archive: copy back per `run.md`. `$OUT/<tag>/exp/` must hold launchers, `exp.json` and the unique files (diffs vs base): `cd tree && find . -xdev -type f -links 1 ! -path '*/__pycache__/*' | tar -czf $OUT/<tag>/exp/overlay.tgz -T -`.
2. In-use check: no live run, chain or waiting flock with a cwd or path in the tree, and no other tree or venv depending on it (shared-dependency check above).
3. **Ask the user**, naming each exact path (no globs). Delete only with an explicit OK for those paths: `rm -rf $E/<name>`. This frees only the tree's unshared bytes; the base and other trees keep their data while any link remains. Never delete a recorded shared dependency.
