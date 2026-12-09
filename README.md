# Formal methods for evolving digital twins

A hands-on tutorial for Samih Eisa’s Research Identity project. The running example is Gait‑Twin, a proposed wearable-driven twin for studying mobility in multiple sclerosis. All lab data, clock ticks, and decision thresholds are synthetic.

**Start here.** Install a Java runtime supported by TLC, download `tla2tools.jar` from the [official TLA+ releases](https://github.com/tlaplus/tlaplus/releases), and place it in this directory. The examples below were run with the v1.7.4 release bundle. Python 3 is sufficient for the trace replay.

## 1. Decide what you want to establish

Johnsen’s ETAPS talk and the accompanying ESOP paper describe a digital twin as a system that manages and composes models while exchanging observations and interventions with its physical counterpart. In Gait‑Twin, an IMU stream feeds an estimator, the estimator proposes a change, and the update protocol decides when that change becomes visible in the active twin. An exploratory rehabilitation recommendation would introduce a separate intervention policy. [ETAPS talk](https://ebjohnsen.org/etaps-formal-methods-meet-digital-twins-challenges-and-opportunities/) · [ESOP paper](https://doi.org/10.1007/978-3-032-22720-1_1)

| Question | Evidence or method | Gait‑Twin example |
| --- | --- | --- |
| Can the software enter a forbidden state? | Design-time model checking | A stale observation must never authorize a slow-state update. |
| Did the implementation follow the rule in this execution? | Runtime verification of observable events | Replay commit receipts against the update rules. |
| Does the estimator represent real mobility for the intended purpose? | Empirical validation and uncertainty quantification | Evaluate calibration, false change detections, and detection delay on held-out longitudinal data. |
| What can the twin infer about the physical system? | Formal analysis using a physical or statistical model, plus evidence for its assumptions | A bound on estimation error would require explicit assumptions about the gait dynamics and the observations. |

**Exercise.** Write two claims beginning with “Every commit…” and “For the intended monitoring task…”. The first is a candidate software requirement. The second needs evidence about the estimator and its intended use. Keep the two claims visible during the lab.

## 2. Specify the update contract

The fast estimator tracks stride-level behavior. The slow estimator proposes updates to a latent mobility state. The lab abstracts a single pending slow-state update and uses a unique evidence revision to identify it. A new accepted evidence snapshot supersedes the pending one. An approval means the policy accepted a candidate based on that snapshot.

| State or action | Meaning |
| --- | --- |
| `now`, `evidence.observedAt` | Logical time at the twin and observation time on a common clock |
| `evidence.rev`, `evidence.quality` | Local revision and a category supplied by the analysis layer |
| `approval`, `activeRevision` | Approved revision and the revision underlying the active twin |
| `Tick`, `Receive` | Time advances or new evidence arrives, possibly with an older observation timestamp |
| `Approve`, `Commit` | The planner approves the current revision, then the executor independently checks and promotes it |
| `receipt` | Snapshot of what the executor used at the most recent commit |

Use three safety invariants. Each must hold in every reachable state, including states reached by unusual interleavings.

1. **Freshness.** At commit, the age of the observation lies between zero and the freshness limit, inclusive.
2. **Approval binding.** The committed evidence revision equals the approved revision.
3. **Acceptable evidence.** Only an `ok` snapshot can support a commit. It represents the result of uncertainty, credibility, and other evidence checks in the exercise.

In the lab the maximum age is one logical tick, the clock has four values, and at most two evidence revisions arrive. The receive action can choose any of four quality categories and any observation tick up to the current time. Time, evidence arrival, planning, and execution can interleave. The spec assumes an atomic commit and a common clock. A deployed twin also needs a concrete rule for identifying the evidence snapshot, handling late arrivals, and bounding clock error. Receipt fields describe the commit moment so a later clock tick cannot make a historical commit fail the freshness invariant.

**Exercise.** An observation is captured at tick 0 and approved at tick 1. Can it commit at ticks 1 and 2? Would your answer change if the evidence had arrived at tick 1? The contract uses observation time, so tick 1 is allowed, tick 2 is blocked, and the arrival time leaves those verdicts unchanged.

## 3. Check the baseline and find two counterexamples

Open `GaitTwin.tla`. Start with `Init`, then read `Next` as a choice among actions. A primed variable describes its value after the action. `UNCHANGED` lists the variables carried over. The spec permits stuttering, which is a step with no state change.

Run these from the extracted directory.

```bash
java -cp tla2tools.jar tlc2.TLC -workers 1 -config safe.cfg GaitTwin.tla
java -cp tla2tools.jar tlc2.TLC -workers 1 -config stale.cfg GaitTwin.tla
java -cp tla2tools.jar tlc2.TLC -workers 1 -config replaced.cfg GaitTwin.tla
java -cp tla2tools.jar tlc2.TLC -workers 1 -config reachability.cfg GaitTwin.tla
```

| Configuration | Observed outcome | Read the last state |
| --- | --- | --- |
| `safe.cfg` | All invariants passed across 418 distinct states | The queue emptied within the configured bounds. |
| `stale.cfg` | `CommitWasFresh` failed | The observation was recorded at tick 0, approved at tick 1, and committed at tick 2. Only the commit-time expiry check was skipped. |
| `replaced.cfg` | `CommitUsedApprovedEvidence` failed | Revision 1 was approved. Revision 2 arrived and was committed using that approval. Only the revision check was skipped. |
| `reachability.cfg` | The deliberately false `NoCommit` invariant failed | The trace witnesses a successful commit under the baseline rules. |

The last three commands return nonzero by design. Follow the trace from the first state and compare `approval`, `evidence`, and `receipt`. For a third experiment, add a **revoke** action in a copy of the model that can mark the current revision’s quality as `conflict` after approval. Keep the revision check and temporarily remove the quality check from `Commit`. Run `safe.cfg` and look for a violation of `CommitUsedAcceptableEvidence`. The baseline treats revised quality as new evidence. The extension instead represents revocation as a new verdict about the same evidence.

**Safety and progress.** The lab checks what must never happen and demonstrates that a commit is possible. A useful next requirement would be “Each proposed update receives a commit or a recorded defer decision within D time units.” Model the defer decision and state your assumptions about execution and clock progress before checking it. Under sustained loss of fresh evidence, recorded deferral can be the correct outcome. The bounded exercise permits terminal states, so its configurations disable TLC’s deadlock check. A long-running service should model what it does during missing data and recovery explicitly.

## 4. Replay the same rules against execution records

```bash
python monitor.py receipts.jsonl
```

One receipt passes at the exact age limit. Three receipts are flagged for expiry, revision mismatch, and unknown quality, respectively. The script returns 1 for this mixed trace. The stale and replacement records reproduce the relevant fields from the two model-checking counterexamples.

For a prototype, publish committed update records with a candidate ID, evidence revision, event and commit timestamps, quality verdict, and estimator and policy versions. Re-read the approval, snapshot version, and active twin version at the same atomic boundary that publishes the update. A compare-and-swap or a transaction can implement the atomicity assumed in the lab. If a candidate can be recomputed from the same evidence, approve the candidate ID as well as the evidence revision.

A monitor that sees only commit receipts can check the values recorded at commit. To independently establish that an approval event actually preceded the commit, correlate approval and commit logs by candidate and evidence revision. Include log completeness or explicit unknown verdicts when the monitor cannot establish event order or receives partial data.

**Exercise.** Change the observation time in the first receipt to a tick after its commit time. Replay the trace and check which requirement detects it. Then write an assertion you could apply when a commit receipt references a policy version that changed after approval. [RTAMT documentation and examples](https://github.com/nickovic/rtamt)

## 5. Connect the lab to your research

| Ongoing work | What to specify or investigate |
| --- | --- |
| Gait‑Twin and MAPE‑K | **Monitor** captures timestamped observations. **Analyze** runs data assimilation and returns uncertainty and credibility evidence. **Plan** issues a version-bound decision. **Execute** rechecks the decision and promotes the candidate atomically. **Knowledge** stores evidence snapshots, configuration versions, policy versions, and audit records. Model the protocol in TLA+ and use shadow replay to compare its decisions with the current pipeline. |
| Continuous validation and evidence theory | Keep estimator uncertainty, source conflict, and missing evidence separately observable in Analyze. Explore how the policy should respond to a confident estimate supported by conflicting sources. Validate thresholds on held-out data and compare calibration, mobility change detection, and the fraction of time updates remain deferred. |
| EDT PC4 SYNCHRONIC | Specify synchronization in terms of observation age, time from eligible candidate to publication, and conditions for deferral. Inject jitter, delay, reordered messages, and clock skew. Compare always-commit, plan-time-only gating, and commit-time revalidation under identical estimator and network traces. |
| DTSOL and co-simulation | Specify which model artifact can resume from which checkpoint, how logical time advances, and whether a consumer can see mixed model and schema versions during switching. Use TLA+ for ordering and recovery. Add UPPAAL where a clock deadline needs a formal bound. HELICS or FMI co-simulation can provide execution traces and exercise the assumptions at component boundaries. |

Read the [PC4 project brief](https://edtlab.fr/en/focused-projects/fp4) for its explicit focus on freshness, availability, reliability and real-time synchronization. Compare the update-policy question to [Mertens and Denil’s continuous validation study](https://arxiv.org/abs/2512.04117), which uses validation metrics to detect deviations and proposes correcting errors through parameter estimation. Use [HEDA‑HF](https://doi.org/10.1016/j.array.2026.100738) as a healthcare architecture comparison for design-time verification. Review [Biglari and Denil on real-time model switching](https://www.sciencedirect.com/science/article/pii/S1569190X26001188) when adding alternate models or fallback configurations. Read [Semantic Drift Management in Digital Twins](https://researchportal.list.lu/publications/detail/semantic-drift-management-in-digital-twins) for changes in semantics across heterogeneous models.

## 6. Turn open challenges into experiments

| Challenge | Experiment or property |
| --- | --- |
| Linking the twin to a partially observed physical system | State the estimator’s observation and calibration assumptions. Inject sensor dropouts and bias in simulation, then measure how forecast coverage and update decisions change. |
| Correctness during self-adaptation | Approve a candidate, then change the policy, model version, or evidence revision before commit. Specify which changes invalidate approval. Check that rollback cannot silently mix state and configuration versions. |
| Model heterogeneity and composition | Treat units, timestamps, model version and the meaning of each output as interface contracts. Swap an estimator or component and test whether its promises still meet downstream assumptions. |
| External knowledge and semantic drift | Change the definition or unit of a gait feature without changing its name or numeric type. Test whether a versioned schema and provenance record detect the mismatch before the slow state uses it. |
| Scaling formal verification | Abstract continuous values into categories, document which distinctions were lost, and keep the discrete protocol model small. Use quantitative tools for selected timing or probability questions where those distinctions matter. |

These are applied exercises inspired by the ESOP paper’s discussion of heterogeneous models, correctness, self-adaptation, and external knowledge. For its research framing, read the [full preprint](https://ebjohnsen.org/publication/26-etaps/26-etaps.pdf). For formal design of the loop itself, see [de la Iglesia and Weyns on MAPE-K formal templates](https://doi.org/10.1145/2724719).

**First study.** Ask whether binding approval to immutable evidence and model versions, with revalidation at commit, rules out stale or mismatched updates under asynchronous delivery while preserving timely updates when eligible evidence is available. Model-check the failure cases, then run paired replays with the same observations and perturbations across the three policies in Step 5. Keep the estimator fixed to isolate the protocol effect. Measure invalid commits, valid updates deferred, time from eligible candidate to commit, and time spent with evidence older than the agreed freshness limit. When there is a known change in the replay, measure detection delay as a separate outcome. Use a labeled or synthetic disturbance scenario before claiming anything about real patient trajectories. The research question is a candidate contribution. Prior-work comparison and evaluation across more than one estimator or twin would help establish its scope and novelty.

## 7. Pick tools by property

| Tool | Use when you need to check | Suggested order |
| --- | --- | --- |
| [TLA+ and TLC](https://github.com/tlaplus/tlaplus) | Concurrent state transitions, invariants, ordering, retries, and liveness under explicit assumptions | Start here with the supplied model. |
| [Python](https://docs.python.org/3/) and [RTAMT](https://github.com/nickovic/rtamt) | Replay simple event predicates in Python. Use Signal Temporal Logic (STL) for time-dependent constraints over sampled signals, such as a score remaining above its threshold for a window. | Add monitoring once events and timestamps are defined. |
| [UPPAAL](https://docs.uppaal.org/) | Timed automata and deadline properties, such as reaching Commit or Defer by a deadline under bounded delays | Add when timing is central to the PC4 experiment. |
| [PRISM](https://www.prismmodelchecker.org/about/) | Probabilities and rewards in a DTMC or an MDP, such as minimum probability of receiving fresh evidence before a deadline over modeled scheduling choices | Use once transition probabilities can be justified. Sweep plausible values. A model probability describes the assumed stochastic system. |
| [KeYmaera X](https://keymaerax.org/) | Proofs for hybrid dynamical systems combining discrete control and continuous evolution | Consider when a continuous model and an intervention policy are explicit. |
| [HELICS](https://helics.org/) and [FMI](https://fmi-standard.org/) | Run co-simulation or exchange dynamic simulation components and obtain traces for checking | Use for a DTSOL or second-domain case study after specifying its component contracts. |

The first milestone is a small, reproducible protocol artifact that reports what TLC checked, how runtime events map onto the specification, and how the policies behave under delayed and conflicting evidence.
