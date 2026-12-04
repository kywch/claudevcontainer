---
name: b200
description: Work on the shared GPU host `b200` (ssh alias). Two jobs — (1) run a training/eval/profiling job end to end: sync the repo, pause GPU co-tenants (vLLM, ARC-AGI benchmark, ...), hold VRAM, launch, watch, copy checkpoints back, eval, always restore paused services; (2) manage experiment trees: hardlinked copies of a base tree, file overlays, manifests, INDEX, GPU-lock queue with reordering, archive-then-delete cleanup. Use when the user asks to train, eval or profile "on b200", pause/restart b200 vllm or arc agi, hold N GB of VRAM, or asks for a new experiment tree / arm / variant, overlay, queue/append/reorder runs, queue status, or tree cleanup on the GPU host.
---

# b200

Host `b200`. Shared root `R=/NHNHOME/WORKSPACE/26motir001_F`. GPU lock `$R/.b200-gpu.lock`; VRAM-hold pid `$R/.vram-hold.pid`. These are the only definitions of these values; the references use them.

Read the reference that matches the request before acting. Read both when a run is launched from an experiment tree.

| Request | Read |
|---|---|
| train / eval / profile a job, pause or restart co-tenants, hold VRAM, copy back, restore | `references/run.md` |
| new experiment tree/arm/variant, overlay, launchers, verify, queue/append/reorder, status, INDEX, cleanup | `references/exp.md` (helper script: `exp.sh` in this dir) |

## Which tree and which launch

- Plain one-off run: `run.md` — full checkout `$R/<repo>-<sha>`, launch with fail-fast `flock -n` on the lock.
- Variants, arms, or runs queued behind other runs: `exp.md` — hardlinked trees under `$R/exp/<name>/tree`, launch with blocking `flock` so runs queue (at most one waiting chain).
- A direct `run.md` launch does not wait behind `exp.md` chains; it fails fast when the lock is held. That is intended.
- Pausing co-tenants, the VRAM hold, watching, copy back and restore always follow `run.md`, including for queued experiments.

## Shared rules

- Keep ssh output out of the main agent: delegate to a subagent (balanced model such as Sonnet, not the cheapest, because the host is shared) that returns ≤10 lines.
- Never touch co-tenants, the VRAM hold, the lock file, or a running job unless the request is to pause/restart them.
