---
title: "Probe B2: what the experiment compares"
status: in-progress
date: 2026-12-03
---

# Probe B2: what the experiment compares

## Problem

Note 0002 §7.2 describes probe B2 as "Do models collapse under CCA conditions?". It lists three changes eshr makes to how a model is used (tool suggestion through an output schema, no transcript, narrow retry feedback) and proposes isolating them. That description invites a per-call reading: does a single model call do worse under eshr's rules? It also leaves undefined exactly what is compared with what.

This note records a conversation on 3 December 2026 that reframed B2, defined its two arms more closely, and started on the I/O contracts for the constrained arm. The experiment is not yet fully defined.

## What we've covered

### What B2 is for

B2 is a stopping test (§7.1). It should be the **smallest data point that could close the door** on eshr.

The speculation behind it is that models rely on an open-loop harness, because that is how they are trained. The question is **how far they rely on it**. The answer lies somewhere between "completely" and "not at all". The closer it is to "completely", the more it costs to avoid the open-loop harness. The judgement B2 informs is whether that cost is worth paying.

### What is compared

B2 tests whether **eshr's conception of a model-call loop produces output comparable to an open-loop agent (OLA)**. If it doesn't produce anything sensible, the eshr idea probably doesn't work.

The unit of comparison is the whole loop, not the single model call. Individual calls are expected to fail sometimes. That is why eshr embeds every model call in a `prep → call → check` feedback loop (the `guard`, note 0002 §6.4). Task decomposition, meaning how far a task can be narrowed into a larger graph, is B3's question and not B2's.

The note 0002 terms, with the meanings B2 uses:

- **OLA** (note 0002 §2: "open-loop agents"). A familiar open-loop harness. The model's output can include requests for tool calls, and a decision to stop and reply to the user. The model controls its next action, its context (an accumulating transcript) and when it terminates. In B2 it is really the *harness* that is open-loop: the same model is used in both arms.
- **CCA** (§2: "constrainable by construction"). As a general idea, this defines a family, not a single point. eshr can express an OLA as an explicit loop of an LLM node and tool nodes, so CCAs run from that loop down to a fully decomposed workflow. That range is H4's continuum and B3's ladder. **For B2 the CCA is a single guard**: a `prep` graph, a single model call, and a `check` graph, looping on `Retry<Reason>`. Termination belongs to `check`'s `Accept`, not to the model.

So **the eshr graphs to define for B2 are the context assembler (`prep`) and the checker (`check`)**.

### One generic loop, not a design per task

B2 should use **a single `prep → call → check` design across a range of tasks**, not a design tuned to each task. If one generic loop gives sensible output on varied tasks, that is evidence for the eshr conception itself, not for a well-tuned design.

The consequence is that everything task-specific has to enter as **data in the input**, not as graph design. The I/O contracts carry the weight, so defining the experiment **starts with the I/O contracts that license connecting eshr atoms**.

### First sketch of the contracts

This extends the guard signatures in note 0002 §6.4. It is a starting point for revision, not a settled design.

```
Task      = { goal: Text, context: [Doc], output_schema: Schema,
              acceptance: [Criterion] }        -- task-supplied data
State     = { attempts: [(Raw<T>, Reason)] }   -- or empty: a prep choice
Feedback  = Reason

prep  : (Task, State, Feedback?) → CallInput   -- renders the prompt
call  : CallInput → Raw<T>
check : (CallInput, Raw<T>) → Accept<T> | Retry<Reason> | Escape<Failure>

Reason    = SchemaInvalid{path} | CriterionFailed{id} | …
Failure   = Exhausted | CallError{…} | …
```

### Which harness suits which task is open

An earlier draft of this thinking assumed that tasks needing exploration suit the OLA, and tasks whose context can be worked out up front suit the guard. That is an assumption, not a finding. The CCA gives more immediate feedback on what the model actually produced, so it could converge faster, including on some tasks that look exploratory. **Which harness suits which task is something B2 measures.**

### Measures

- **Task success**, on the same tasks, with the same model and the same tools available to both arms.
- **Convergence**: how many calls, or how many tokens, each arm takes to reach acceptable output. This follows from the point above, and it also makes the comparison fair, because the guard gets several attempts per call.

### Fixed maximum tries are in question

Note 0002 says "max tries, no budgets" (§6.6), and the guard takes a `max_tries` (§6.4). Experience with myelin, where redrafts are capped, argues against a fixed cap: a cap stops on the count, whether or not the loop is getting anywhere. **Ideally, the evaluation would assess how likely the loop is to reach good-enough output eventually**, and stop on that.

Two ways to make that assessable came up:

- A **progress measure**, borrowed from loop-termination proofs: a quantity that should fall on every iteration, such as uncovered keys, failing schema fields or failing criteria. Stopping becomes deterministic: no improvement in k rounds, the same `Reason` repeating, or outputs oscillating. Where no such measure exists, the loop is weak, and the constrainedness profile (§6.9) should say so.
- A **model's estimate** of eventual success. That is less assessable, because it makes the stopping decision another weak step.

A hard ceiling might stay as a backstop that should almost never fire. When it fires, that would be reported as a finding about the loop, not as a normal way for a run to end.

For B2 itself, this need not be settled first. Loops could get a generous allowance, with every trajectory logged (each iteration's `Reason` and whether the loop eventually succeeded). The logs would then show which stopping rules would have worked.

## Open questions

- **Where do tools live in a generic loop?** A generic `prep` can't know which tools a task needs. Either the task supplies all its context up front in `Task.context`, which makes the loop tool-free, or `T` becomes a sum such as `Answer | Request<Tool, Args>`. In the second case `check` validates requests, and the guard runs them deterministically and feeds the results back through `State`. That is closer to the OLA, and a fair comparison may need it. This is probably the biggest decision in the contracts.
- **What can a generic `check` check?** Schema validity, plus the task's `acceptance` criteria. Those criteria have to be in a form generic code can evaluate: deterministic predicates, or a model-judge criterion that gives only weak endorsement. Do B2's tasks need deterministically checkable acceptance?
- **How rich is `Reason`?** An enum such as `CriterionFailed{id}` is the eshr ideal. Adding a text detail field is the fallback if models can't recover from the enum alone. That could be run as a variant, which is what remains of the original B2 bullet about narrow retry feedback.
- **Does `State` keep earlier attempts?** If it does, the context includes a history. If it doesn't, every retry starts fresh apart from the `Reason`.
- **Who judges success?** A suggestion not yet discussed: success should be judged by a grader outside both arms, fixed before either runs, because `check` is part of the system under test. For tasks with cheap checks, the grader and `check` may run the same test.
- **What is the stopping criterion?** The §7.1 method needs it written down before the test runs. One suggested shape, not yet discussed: **pass** if the generic guard reaches roughly X% of OLA success, and **stop** if it falls below Y% and a round or two of cheap improvement doesn't close the gap. X, Y and what counts as a round are judgements about how much assessability is worth.
- **What replaces fixed maximum tries?** This is in question for eshr generally (§6.4, §6.6), not only for B2. Is a progress measure enough, and what happens where no measure exists?
- **Are labels in B2's scope?** A suggestion: leave them out, with everything at one level, so B2 tests the loop and not information-flow control, which B1 covered.
- **Which tasks?** This is still open from note 0002 §7.2. A range is now needed, chosen to exercise one generic loop. myelin's drafter → reviewer → reviser loop remains a candidate, with a corpus of real runs to compare against.
- **Which models?** This is still open from note 0010.

## Next steps

- Settle the contracts, starting with where tools live, then `check`'s acceptance criteria, `Reason` and `State`.
- Write down the stopping criterion before anything runs.
- Choose a range of tasks to test the generic loop.
- Reword B2 in note 0002 §7.2 to match this framing: a whole-loop comparison of a generic guard against an OLA, measuring how much models rely on the open loop. Also record that fixed maximum tries are in question (§6.4, §6.6).
