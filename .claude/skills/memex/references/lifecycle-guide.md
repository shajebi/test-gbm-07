# Lifecycle Guide

Use this to decide whether a fact belongs in governed memory, the evidence plane, or not in memory at all.

## First Decision: Governed or Evidence?

### Use Governed Memory When

The knowledge is durable guidance that future runs should treat as a rule, convention, anti-pattern, reviewer focus item, or precedent.

Examples:
- coding convention that should keep applying
- architecture constraint
- business/policy rule
- durable anti-pattern discovered and reviewed
- escalation precedent worth preserving as guidance

### Use Evidence Plane When

The knowledge is an observed event, run artifact, summary, or feedback signal that may later produce a lesson but is not canonical yet.

Examples:
- agent prompt/tool/test progress
- run summary
- review summary
- escalation question + reviewed answer
- PR outcome
- retrieval feedback on whether memory helped

Rule: when in doubt for automatic capture, choose the evidence plane first.

## Governed Memory Lifecycle

### Create

Create a new governed entry when:
- the knowledge should guide future work
- no equivalent durable entry already exists
- the scope/layer/family is clear

Typical create targets:
- `policy_principle`
- `invariant`
- `convention`
- `lesson`
- `anti_pattern`
- `reviewer_focus`
- `escalation_precedent`
- `operational_heuristic`

Always read first before creating.

### Update

Update when:
- the intent is unchanged
- the wording, enforcement, metadata, validity window, or scope needs refinement

Do not update when the old rule is fundamentally replaced. Create a new one and deprecate or supersede the old one.

### Deprecate

Deprecate when:
- the rule is being phased out
- it may still apply to in-flight work
- a replacement exists or is coming

Deprecated entries keep their enforcement meaning.

### Archive

Archive when:
- the rule is no longer relevant at all
- you do not expect it to apply again

### Invalidate

Invalidate when:
- the rule was wrong
- the lesson was misleading
- the guidance should never have been followed

### Promote

Promotion is the path from reviewed lesson candidate to governed memory.

Use promotion when:
- candidate status is approved
- the target durable type is clear
- provenance back to evidence matters

Never promote an unreviewed candidate.

## Evidence Plane Lifecycle

### Capture Session

`capture_session_start` / capture-session create:
- use when a coding-agent run or analysis session starts

`capture_session_finish`:
- use when the run ends
- final status is usually `ended` or `abandoned`

### Observation

Use an observation for:
- prompt submission
- tool start/finish/error
- file-write summary
- command result
- test result
- subagent event
- run milestone

Observations are searchable evidence, not durable guidance.

Correction path:
- prefer a new observation that `supersedesObservationId` the old one if the earlier event summary was wrong

### Evidence Bundle

Use a bundle when:
- multiple observations should be summarized into a run/task/review/incident/research summary
- you want a compact source for later lesson generation

Correction path:
- create a new bundle and set `supersedesBundleId`

### Retrieval Feedback

Use retrieval feedback when:
- a retrieved item helped
- a result was stale
- a result was a false positive
- needed context was missing

This is evidence for later ranking and learning loops, not a governed rule.
When feedback targets an evidence bundle or linked observation, later
`lesson_generate` calls now carry that helpful/stale/missing-context signal into
the reviewable candidate.

### Escalation Event

Use an escalation event when:
- the agent needed human review or override
- the reviewed answer should be preserved for future lesson generation or precedent mining

Escalation events do not automatically become governed memory.

### PR Outcome

Use a PR outcome when:
- a pull request result matters for later learning
- you want to connect observations/reviews to merged/rejected/closed outcomes

PR outcomes are especially useful as sources for `lesson_generate`.

## Lesson Candidate Lifecycle

### Capture

Two paths exist:

1. **Manual candidate**
   - use `lesson_capture`
   - best when the lesson text is already known

2. **Evidence-driven candidate**
   - use `lesson_generate`
   - source can be:
     - evidence bundle
     - escalation event
     - PR outcome
   - evidence-bundle generation may cluster related repeated-run bundles into one candidate with combined evidence refs
   - repeated generation reinforces the existing candidate instead of creating a new duplicate
   - review can use `reviewSignals`, `reviewPriorityScore`, `conflictRefs`, and `conflictSummary` as hints, but promotion is still a human decision

### Review

Candidate states:
- `captured`
- `approved`
- `rejected`
- promoted/persisted state recorded after promotion

Preferred MCP review path:
- call `lesson_review` to mark the candidate approved or rejected
- call `lesson_promote` only after approval

Review before promotion. Reject when the lesson is low-signal, redundant, or too context-specific.
Higher `reinforcementCount` is a useful signal that the lesson keeps reappearing across runs.
Stale unreviewed candidates can auto-reject lazily on read/list/promote.

### Promote

Promote only approved candidates into the governed plane.

Typical target types:
- `lesson`
- `anti_pattern`
- `convention`
- `policy_principle`
- `invariant`
- `operational_heuristic`

## Coding-Agent Decision Tree

```text
Do I need a durable rule now?
  yes -> governed memory create/update/deprecate/promote
  no  -> evidence plane

Am I recording automatic session activity?
  yes -> capture session / observation / evidence bundle

Do I have enough evidence to propose a lesson?
  yes -> lesson_generate

Has the lesson been reviewed and approved?
  yes -> lesson_promote
  no  -> keep as candidate
```

## Safe Defaults

- automatic capture -> evidence plane
- explicit “remember this rule” -> governed plane
- ambiguous learning -> evidence bundle first, then lesson candidate
- ambiguous scope -> choose narrower scope
- no live memory backend -> do not fabricate, fall back to repo artifacts
