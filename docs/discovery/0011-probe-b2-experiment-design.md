---
title: "Probe B2: what the experiment compares"
status: in-progress
date: 2026-12-03
---

# Probe B2: what the experiment compares

## Problem

Note 0002 §7.2 describes probe B2 as "Do models collapse under CCA
conditions?". It lists three changes eshr makes to how a model is used
(tool suggestion through an output schema, no transcript, narrow retry
feedback) and proposes isolating them. That description invites a
per-call reading: does a single model call do worse under eshr's
rules? It also leaves undefined exactly what is compared with what.

This note records a conversation on 3 December 2026 that reframed B2,
defined its two arms more closely, and started on the I/O contracts
for the constrained arm. The experiment is not yet fully defined.

## What we've covered

### What B2 is for

B2 is a stopping test (§7.1). It should be the **smallest data point
that could close the door** on eshr.

The speculation behind it is that models rely on an open-loop harness,
because that is how they are trained. The question is **how far they
rely on it**. The answer lies somewhere between "completely" and "not
at all". The closer it is to "completely", the more it costs to avoid
the open-loop harness. The judgement B2 informs is whether that cost
is worth paying.

### What is compared

B2 tests whether **eshr's conception of a model-call loop produces
output comparable to an open-loop agent (OLA)**. If it doesn't produce
anything sensible, the eshr idea probably doesn't work.

The unit of comparison is the whole loop, not the single model
call. Individual calls are expected to fail sometimes. That is why
eshr embeds every model call in a `prep → call → check` feedback loop
(the `guard`, note 0002 §6.4). Task decomposition, meaning how far a
task can be narrowed into a larger graph, is B3's question and not
B2's.

The note 0002 terms, with the meanings B2 uses:

- **OLA** (note 0002 §2: "open-loop agents"). A familiar open-loop
  harness. The model's output can include requests for tool calls, and
  a decision to stop and reply to the user. The model controls its
  next action, its context (an accumulating transcript) and when it
  terminates. In B2 it is really the *harness* that is open-loop: the
  same model is used in both arms.
- **CCA** (§2: "constrainable by construction"). As a general idea,
  this defines a family, not a single point. eshr can express an OLA
  as an explicit loop of an LLM node and tool nodes, so CCAs run from
  that loop down to a fully decomposed workflow. That range is H4's
  continuum and B3's ladder. **For B2 the CCA is a single guard**: a
  `prep` graph, a single model call, and a `check` graph, looping on
  `Retry<Critique>`. Termination belongs to `check`'s `Accept`, not to
  the model.

So **the eshr graphs to define for B2 are the context assembler
(`prep`) and the checker (`check`)**.

### One generic loop, not a design per task

B2 should use **a single `prep → call → check` design across a range
of tasks**, not a design tuned to each task. If one generic loop gives
sensible output on varied tasks, that is evidence for the eshr
conception itself, not for a well-tuned design.

The consequence is that everything task-specific has to enter as
**data in the input**, not as graph design. The I/O contracts carry
the weight, so defining the experiment **starts with the I/O contracts
that license connecting eshr atoms**.

### First sketch of the contracts

This extends the guard signatures in note 0002 §6.4. It is a starting
point for revision, not a settled design.

```
Task      = { goal: Text, context: [Doc], output_schema: Schema,
              acceptance: [Criterion] }        -- task-supplied data
Feedback  = (CallInput, Critique)              -- previous call's input,
                                               -- and check's critique of it

prep  : (Task, Feedback?) → CallInput          -- renders the prompt
call  : CallInput → Raw<T>                     -- the call's output
check : (CallInput, Raw<T>, CheckState)
        → (Accept<T> | Retry<Critique> | Escape<Failure>, CheckState)

Critique  = SchemaInvalid{path} | CriterionFailed{id} | …
Failure   = NotConverging | CallError{…} | …
```

**The loop-back.** When `check` judges that the output does not
complete the task, it returns a **critique** to `prep`. The critique
is the basis for improvement. It does not have to stand on its own:
`prep` reads it together with the `CallInput` of the previous call.
Whether `prep` at t1 should also see the call's output from t0 is
undecided (see the open questions).

**State belongs to `check`, not `prep`.** `prep` doesn't need state:
the previous `CallInput` and the critique carry what it needs. State
is needed on the other side, so that `check` can judge **whether
improvement is actually taking place**, by comparing the current
attempt and its verdict with earlier ones. Two things follow:

- **It respects the `Raw<T>` rule.** Note 0002 §6.4 says `Raw<T>` may
  flow only into a checker. `CheckState` may therefore hold earlier
  outputs as well as earlier verdicts. A `prep`-side state holding
  them would not type-check, so `prep` state could not carry earlier
  attempts.
- **It is where the convergence judgement lives.** With a history,
  `check` can return `Escape<NotConverging>` when attempts stop
  improving, instead of the guard stopping at a fixed `max_tries`
  (below).

### Measures

- **Task performance**, as measured by a grader, on the same tasks,
  with the same model and the same tools available to both arms.
- **Convergence**: how many tokens, and of what type (input, output,
  cached...) each arm takes to reach acceptable output. This follows
  from the point above, and it also makes the comparison fair, because
  the guard gets several attempts per call.

### Fixed maximum tries are in question for eshr generally

Note 0002 says "max tries, no budgets" (§6.6), and the guard takes a
`max_tries` (§6.4). Experience with myelin, where redrafts are capped,
argues against a fixed cap: a cap stops on the count, whether or not
the loop is getting anywhere. **Ideally, the evaluation would assess
how likely the loop is to reach good-enough output eventually**, and
stop on that.

Two ways to make that assessable came up:

- A **progress measure**, borrowed from loop-termination proofs: a
  quantity that should fall on every iteration, such as uncovered
  keys, failing schema fields or failing criteria. Stopping becomes
  deterministic: no improvement in k rounds, the same critique
  repeating, or outputs oscillating. `check` would compute it from
  `CheckState`. Where no such measure exists, the
  loop is weak, and the constrainedness profile (§6.9) should say so.
- A **model's estimate** of eventual success. That is less assessable,
  because it makes the stopping decision another weak step.

### The loop's stopping rule: a decision model in `check`

`check` decides whether the model's output is a good enough response
to `prep`'s input, and whether the loop is still converging. A
**decision model** does this, as one element of `check`.

The model available is GPT-6 Luna-decisions. OpenAI's Decisions API
(`POST /v1/decisions`, served by `gpt-6-luna`) evaluates text and JSON
and returns typed answers, not prose, up to 400 questions per request:
a `predicate` returns the probability that a condition holds; a
`choice` returns one of the supplied values with probabilities and a
confidence; a `score` returns a probability-weighted level from 2 to
10 ordered levels. It is cheap ($0.10 per million input tokens, output
not charged), though `check`'s calls still count towards the CCA's
cost.

How it fits the contracts:

- **Each acceptance criterion becomes a predicate question.** That
  makes a generic `check` straightforward: criteria are plain-language
  task data. The critique is structured, for example
  `CriterionFailed{id, p}`: a model judges, but the shape is fixed.
  Prose critique, if needed, comes from another element of `check`.
- **Convergence is judged from the probabilities.** Per-criterion
  probabilities recorded in `CheckState` on each iteration form a
  trajectory. The model judges each attempt; deterministic code judges
  the trend (rising, flat, oscillating). That is more assessable than
  asking a model whether the loop will converge.
- **Thresholds are not given.** The Decisions guide does not claim
  calibrated probabilities, and says to set thresholds from labelled
  examples. Logging full probabilities lets accept thresholds be
  studied afterwards, like other stopping rules.

**The risk: `check` and the grader may be too alike.** If the grader
judged as `check` does, the CCA would in effect be trained against the
grader's twin, getting repeated feedback from its judgement while the
OLA gets none, which would bias the result towards the CCA. Only one
decision model is available, so B2 is exposed to this. In mitigation:

- the decision model is only one element of `check`; and
- the grader would likely work in ways that are not a straightforward
  decision-model call: for example, another model writes a summary
  critique of the output that the grader judges, or there is no
  grader, and another model produces a structured output that includes
  a score.

### Whether B2 closes the door is a human judgement

No threshold set in advance could say what degree of reliance on the
open loop makes eshr not worth pursuing. The decision is made by a
person when all the experiments are in (note 0002 §7.1).

### A hard ceiling

A hard ceiling might stay as a backstop that should almost never
fire. When it fires, that would be reported as a finding about the
loop, not as a normal way for a run to end.

For B2 itself, this need not be settled first. Loops could get a
generous allowance, with every trajectory logged (each iteration's
critique and whether the loop eventually succeeded). The logs would
then show which stopping rules would have worked.

## Open questions

- **Where do tools live in a generic loop?** A generic `prep` can't
  know which tools a task needs. Either the task supplies all its
  context up front in `Task.context`, which makes the loop tool-free,
  or `T` becomes a sum such as `Answer | Request<Tool, Args>`. In the
  second case `check` validates requests, and the guard runs them
  deterministically and feeds the results back to `prep`. How they
  travel (in `Feedback`, or a store `prep` reads) is part of this
  question. That
  is closer to the OLA, and a fair comparison may need it. This is
  probably the biggest decision in the contracts.
- **What can a generic `check` check?** Schema validity, plus the
  task's `acceptance` criteria. Those criteria have to be in a form
  generic code can evaluate: deterministic predicates, or a
  model-judge criterion that gives only weak endorsement. Do B2's
  tasks need deterministically checkable acceptance?
- **What form does the critique take?** A structured critique from a
  deterministic `check`, such as `CriterionFailed{id}`, is the eshr
  ideal. Free text written by a model judge is richer, but it is model
  output entering `prep`: the tainted loop-back channel of note 0002
  §6.7, and only weak endorsement. Running both could be a variant,
  which is what remains of the original B2 bullet about narrow retry
  feedback.
- **Should `prep` at t1 see the call's output from t0?** Seeing it
  would let the model revise its attempt rather than redraft from the
  previous input and the critique. But the output is `Raw<T>`, which
  note 0002 §6.4 lets flow only into a checker. Allowing it would need
  either a deliberate exception for the loop-back channel, or `check`
  emitting a view of the attempt that `prep` may see.
- **What goes in `CheckState`?** Earlier verdicts only, or earlier
  outputs too, and how "improving" is judged from it: deterministically
  (a progress measure) or by a model (weak).
- **Who judges success?** A suggestion not yet discussed: success
  should be judged by a grader outside both arms, fixed before either
  runs, because `check` is part of the system under test. For tasks
  with cheap checks, the grader and `check` may run the same test.
- **Is the gateway's `luna-decisions` the Decisions API?** The
  gateway exposes model endpoints only, and `luna-decisions` is one of
  them. Nobody is known to have used it yet. Does it accept Decisions
  API requests (`questions`, typed answers), or is it something else
  behind a chat-completions path? Note 0010 tested chat completions
  only.
- **What other elements does `check` have?** The decision model is
  one. What produces prose critique, if the loop needs it, and what
  turns probabilities into accept, retry or `NotConverging`?
- **How does the grader work?** It should score OLA and CCA
  independently, and not as a straightforward decision-model call.
- **What replaces fixed maximum tries?** This is in question for eshr
  generally (§6.4, §6.6), not only for B2. The sketch above has
  `check` return `Escape<NotConverging>` from `CheckState`. Is a
  progress measure enough, and what happens where no measure exists?
- **Are labels in B2's scope?** Labels were tested in B1; they are not
  in scope for B2.
- **Which tasks?** This is still open from note 0002 §7.2. A range is
  now needed, chosen to exercise one generic loop. myelin's drafter →
  reviewer → reviser loop remains a candidate, with a corpus of real
  runs to compare against.
- **Which models?** This is still open from note 0010.

## Next steps

- Settle the contracts, starting with where tools live, then `check`'s acceptance criteria, the critique, whether `prep` sees the previous output, and `CheckState`.
- Test whether the gateway's `luna-decisions` endpoint accepts Decisions API requests.
- Choose a range of tasks to test the generic loop.
- Land the matching changes to note 0002 (B2 reworded in §7.2, the §7.1 method change, fixed maximum tries in question in §6.4 and §6.6), which are on their own branch.
