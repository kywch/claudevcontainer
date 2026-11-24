---
name: auto-optimize
description: Scope, plan, run, and resume bounded autonomous performance experiments with a pinned baseline, repeatable A/B measurements, correctness gates, and a hard deadline. Use for auto-opt, performance autoresearch, or timed optimization sweeps.
---

# Auto-optimize

## Ask, plan, and set up scratch

Read the request, repo instructions, benchmark entry point, and prior results. Ask one short batch of unresolved questions that could change the run. Cover the metric and workload to optimize, acceptable correctness drift, and allowed files, compute, spend, and time as needed. Offer defaults and reuse answers already given. While awaiting replies, do independent read-only discovery or authorized scratch setup. Proceed with stated, reversible defaults for optional inputs. Wait for answers before work that depends on unresolved authorization, scope, or correctness requirements.

For a fresh run, create a unique scratch directory under the repo's scratch location or another permitted location. Put trial changes in reversible patches or an isolated checkout. Keep `plan.md`, a timestamped experiment ledger, and `runs/<trial-id>/` with commands, logs, raw metrics, and exit status in that directory. Preserve the scratch path across interruptions and include it in the kickoff and final report.

Write `plan.md` before running trials. Include answers and assumptions, the anchors below, a ranked seed queue, phase budgets, and stop criteria. For unfamiliar bottlenecks, time-box a search of relevant papers, upstream docs, and past attempts. Record sources alongside the hypotheses they inform. Share a short plan summary and start the authorized run. For a plan-only request, deliver the plan and end there. For execution, start the wall clock when taking ownership of execution, including setup, and persist the UTC start and immutable absolute deadline in a form the runner can enforce.

## Set anchors before the first trial

- **Reference.** Pin stock or the independent correctness oracle and the starting incumbent. Record revisions, local diff hash if dirty, dependency and model versions, commands, hardware, resource limits, and benchmark config. Compare candidates to the rolling incumbent and final stack to the original reference. Keep those identities explicit when resuming.
- **Workload.** Freeze representative inputs, seeds, shapes, timing boundaries, and evaluator. Check actual coverage and input mix before freezing. Keep confirmation inputs separate from fitting and candidate selection. If the harness or workload changes materially, version it and rerun affected controls and candidates.
- **Decision.** Declare minimum useful gain, allowed regressions, and how comparisons must clear noise and uncertainty. Start with repeated A/A on target hardware. Log the resolved configuration for each arm and verify the A/A arms are identical. Use paired/interleaved warm A/B when practical. Save raw measurements and measure setup, memory, or tail latency where the change can shift cost. Recheck unchanged controls after environment changes or suspected drift. If the control moves enough to explain the gain, invalidate cross-run claims and repeat within one allocation or process.
- **Scope.** Record owned job IDs, lock ownership, and anything requiring restoration. Allocate only authorized resources. Follow explicit limits on commits, remote writes, spend, and deployment.

## Bound execution

Use the user's wall-clock, spend, and resource limits. Without a requested duration, default to **60 minutes** total. Aim for **15–30 minutes per candidate** or less. Reserve the final **15% of the window, capped at 30 minutes**, for confirmation, reporting, and cleanup. Increase the reserve up front when confirmation needs more time. Before launch, check that setup, candidate gate, and timing fit before closeout, and confirmation fits inside the reserve. Cap each job at its phase boundary. Use a runner or scheduler timeout that also applies to detached children. A resumed run keeps its recorded deadline. Require a fresh user-authorized window for more time.

Keep a ranked queue and a timestamped ledger. For each candidate, record hypothesis, measured bottleneck, smallest useful A/B, gate, and abandonment condition. Test one change at a time where feasible. Give concurrent workers separate files and output dirs, with one owner of the ledger and exclusive resources. Follow the user's status cadence. Default to a brief update every 5 minutes during long unattended runs and on major changes. Include best result, current work, and time remaining.

## Run the loop

1. Profile the current bottleneck. Gate the smallest promising change cheaply, then benchmark on the target workload and hardware. Match comparison budgets and control unrelated settings. If a change requires retuning, give each arm the same tuning budget. Use profiling to explain results and uninstrumented timing for speed decisions unless profiling overhead is the metric.
2. Validate against the pinned independent reference. Exact changes must preserve the declared observable behavior. Where baseline is nondeterministic, measure A/A variation and test repeatable boundaries or fixed-input modules. Treat drift separately and require its declared quality gate before promotion. Test fallback, cache invalidation, output lifetime, or concurrency when the change touches them.
3. Keep only candidates that pass correctness and clear the declared speed and regression gates. Record keep, reject, inconclusive, or blocked with artifact paths and the comparator. A noisy, incomplete, or confounded run stays inconclusive. If evidence for a kept candidate is invalidated, roll back to the last independently verified stack and recheck any dependent gains. If a gate needs revision, record why, version it, and rerun or rescore every affected decision before promoting anything.
4. Advance the incumbent, re-profile, and refill the queue after a keep. When independent review is available, use it before final confirmation for changes with subtle correctness risks. Check the final stack against stock and the starting incumbent on held-out input and the normal entry point where feasible. Report component, replay, and end-to-end measurements at their actual scope. Keep full-path promotion provisional if its required evidence is missing or inconclusive.

## Review and refill every 10 ideas

After every 10 distinct tested ideas, have Astra or Fable independently review progress and propose new experiments. Count each idea once when it gets a verdict, including rejections and failures. Keep the count and completed checkpoints in the ledger so resume preserves the cadence. If the queue is running low before the next checkpoint, request an early refill while keeping the regular checkpoint count.

Give the reviewer the plan, ledger, current incumbent, recent profiles, failed trials, and remaining exploration time. Ask it to check conclusions and gates, then rank fresh hypotheses by evidence, upside, and runtime. Each proposal needs a smallest useful trial, comparator, gate, and estimated runtime. Add viable proposals to the queue, aiming for enough work to use the remaining exploration window. Continue valid work while review runs. Record review findings and which proposals were queued. If both models are unavailable, record that and reprofile and refill using the available agent.

## Continue and resume

After each verdict or status update, take the next valid action within the plan. For a failed trial, record the failure and retry when a specific recoverable cause has a bounded fix. Otherwise advance the queue. Pause affected work only when progress depends on user input, authorization, or resources outside the plan. Keep independent work moving while it fits the budget.

On resume, reopen the same scratch directory. Read the plan, deadline, ledger, and latest artifacts. Verify incumbent, current environment, job ownership, and exit status before launching anything. Reattach to an active owned job or record its terminal outcome before moving on. Recover the next queued action and continue with remaining time. If the window expired, close out from saved evidence and clean up any owned jobs.

## Stop and hand off

Use the exploration window while credible trials fit. After four consecutive misses, reprofile and use the review and refill process to find a different line of attack. Start closeout by the reserve boundary and stop any remaining exploration jobs. Start confirmation as soon as the final stack is frozen and resources are ready. Close out early if the user’s explicit stop condition is met, a hard limit or blocker prevents a valid trial, or fresh profiling and review yield no credible in-scope trial that fits. At the deadline or on user stop, terminate owned jobs and confirm their children exited. Restore resources changed by the run, then release its locks. Finish required cleanup if it outlasts the deadline.

Write `results.md` with stop reason, elapsed time and spend, pinned references, kept stack and how to reproduce it, candidate verdicts, raw artifact paths, holdout and end-to-end evidence, remaining uncertainty, and cleanup status. Name the starting incumbent as best verified result if no candidate cleared the gates. Leave provisional findings labeled for follow-up.

## References

- [Karpathy’s Autoresearch](https://github.com/karpathy/autoresearch/blob/master/program.md) describes short trials, a keep/discard/crash ledger, and an autonomous experiment loop. Use this skill’s run deadline and scratch scope.
- [Google Research Tuning Playbook](https://github.com/google-research/tuning_playbook) explains fair comparisons when candidates interact with other settings and how to allocate a limited trial budget.
- [MLAgentBench](https://arxiv.org/abs/2310.03302) illustrates iterative experiment planning, traceable actions, and evaluation against a defined objective.
