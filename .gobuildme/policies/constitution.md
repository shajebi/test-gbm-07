<!-- GENERATED: Do not edit directly. Edit layers/ files and re-merge via gobuildme policies merge. -->
<!-- Merged from: project -->
<!-- Layer digests: project=847783d2d55cc3e4 -->
<!-- Merged at: 2026-04-27T17:49:05Z -->

# Effective Constitution

## General

<!-- PRINCIPLE: simplicity-first -->
<!-- area: general -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- layer: project -->
### Simplicity First
Prefer the smallest coherent change that satisfies the requirement. Avoid speculative abstractions.


<!-- PRINCIPLE: evidence-before-claims -->
<!-- area: general -->
<!-- enforcement: warn -->
<!-- applies_to: all -->
<!-- layer: project -->
### Evidence Before Claims
Back behavioral claims with tests, verification evidence, or concrete runtime proof before declaring work complete.


<!-- PRINCIPLE: reuse-first -->
<!-- area: general -->
<!-- enforcement: block -->
<!-- applies_to: all -->
<!-- evidence_required: false -->
<!-- layer: project -->
### Reuse-First Principle (NON-NEGOTIABLE)

Before creating new code, search the codebase for existing utilities, modules, and patterns that already solve most of the need.



## Engineering

<!-- PRINCIPLE: pr-slicing-rules -->
<!-- area: engineering -->
<!-- enforcement: inform -->
<!-- applies_to: full -->
<!-- evidence_required: false -->
<!-- layer: project -->
### PR Slicing (ADVISORY)

- Each PR addresses one logical concern and is independently revertible
- Large features should be sliced into multiple PRs when they would otherwise be difficult to review safely
- Tests ship with the code and cross-PR dependencies are documented explicitly



# test-gbm-07 Project Policies
<!-- This file is user-editable. Customize for your project. -->
<!-- Org/tribe/squad rules merge automatically above this project layer. -->

## Core Principles

## Bootstrap Context

- Project mode: greenfield
- Ownership scope: personal/solo
- Architecture baseline: run `/gbm.architecture` when you need deeper architecture discovery or refreshed docs

## Governance

The effective constitution supersedes local habits. Amend project-specific rules by editing this layer and regenerating the merged constitution.
