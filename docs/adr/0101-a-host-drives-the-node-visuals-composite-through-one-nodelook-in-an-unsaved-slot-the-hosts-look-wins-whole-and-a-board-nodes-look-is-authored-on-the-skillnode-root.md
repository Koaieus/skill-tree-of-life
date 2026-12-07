---
id: 0101
title: A host drives the node-visuals composite through one `NodeLook` in an unsaved slot; the host's look wins whole, and a board node's look is authored on the SkillNode root
status: accepted
date: 2026-12-07
deciders: owner+agent
supersedes: []
superseded-by: null
revisit-when: "a keystone needs a look tweak that would take more than a new SkillNode root export, or a host needs to drive only part of a look"
sources:
  - "#1884"
  - "skill_node/visuals/node_visuals_composite.gd"
  - "skill_node/skill_node.gd"
  - "skill_node/keystone/keystone_skill_node.tscn"
  - "docs/domain/skillnode-visuals.md"
tags: [skill-node, visuals, scene-composition, editor]
---

# ADR 0101 — A host drives the node-visuals composite through one `NodeLook` in an unsaved slot; the host's look wins whole, and a board node's look is authored on the SkillNode root

## Context
`SkillNode` is `@tool` and pushed eight values (radius, three rim radii, two tints, stake and allocation level) into exported properties of its embedded `NodeVisualsComposite`. The editor saved each as an override in the host scene: 15 lines in four scenes that nothing reads. The composite also runs alone (the lab, the visuals panel, the menu, ADR 0080) and must draw from its own values there. All ten keystone scenes author their look on the SkillNode root (`base_type_color`, `base_radius`, `base_inner_radius`); `base_type_color` is also read by edges, gates, the spike ring and the graph snapshot.

## Decision drivers
- **A sub-scene works alone**: it draws from its own authored values when opened without a host.
- **Nothing derived is saved**: a value a host pushes never lands in a `.tscn`.
- **One home per fact**: a look field is authored in one place, and every reader of a node's colour agrees.
- **A short, typed seam** between host and view.

## Decision
1. **The principle** (owner, 2026-12-07): *"any scene should work always, hence sub-scenes getting exports so they can be tested and tweaked in isolation. the embedding/composition then needs to thread this through properly."*
2. **The push is one object** (owner, 2026-12-07): *"it's such a long list of what could've been just an object. and if things require an object then that object could in some scenes be pre-authored"*; *"nodelook does sound good and even allows scenes to author bespoke looks where needed"*. A typed Resource `NodeLook` carries the values. The composite has an exported `look` of its own and a plain unsaved slot for a host's; the host mutates its look and the Resource's `changed` re-syncs the view.
3. **The host's look wins whole; a board node's look is authored on the SkillNode root** (owner, 2026-12-07, picked *"Root authors, host wins whole"*). No per-field merge. No scene stores a look on a composite embedded in a SkillNode.
4. **The look is the composite's only authored home** (owner, 2026-12-07, picked *"Look is the only home"*). The exports the composite declared for these values are deleted; the fields it inherits from the part base class are unsaved on it and carry the effective value.
5. Pass picks, tentative: the field list (outer radius folds into `radius`; the crest rides along), the menu view as a second host.

## Consequences
- Buys: host scenes store nothing of the look; a standalone scene can pre-author a look; edges and rim cannot disagree on a node's colour; one own/driven pair where there were eight.
- Costs: a keystone can author only what SkillNode exports on its root; a further bespoke field needs a root export first. Standalone scenes and tests that set the old properties set a look instead.

## Alternatives considered
### The authored look is the base; the host overwrites only its own fields
**Most likely revived** if keystones need composite-level tweaks. Lost on *one home per fact*: an archetype tint authored on the composite diverges from `base_type_color`, and a Resource field has no "unset" state, so it needs a mask.
### The SkillNode root exports the `NodeLook`
Lost on *nothing derived is saved*: an inline look is shared by every instance while SkillNode mutates its live fields; every `base_type_color` reader is re-pointed.
### Keep the eight exports; `NodeLook` only in the driven slot
Lost on *a short, typed seam*: no scene can pre-author a look, and the effective value is resolved from two shapes.
### A long typed call (`drive(radius, …)`) into per-value unsaved fields
The owner's first pick, withdrawn the same day: *"feels dirty"*.
### The composite pulls from its host (an exported `host`, or `owner` and its signals)
Has precedent (HealthBar, TerrainBars) and works alone for free. Lost on *a short, typed seam*: the view reads six properties and four signals off the host by name.
### A shared radius resource with a signal
Owner: it *"would still have a default value that needs overriding by parent … not really reducing the problems with what to save"*.
### The composite stops inheriting the part base class
Cleaner type; lost on blast radius against a scope the owner set to the composite only.
