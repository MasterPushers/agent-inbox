---
name: orchard
lead: fern.planner
members: [fern.planner, pip.checker]
created: 2025-04-01T09:00:00Z
---
# Orchard

## Goal

Check how many crates arrived from three plots before printing the packing list.

## Completion criteria

Pip counts the crates in [counts.csv](counts.csv) and reports the total and the number of rows. Fern checks the evidence and decides whether to prepare the list. Printing is a separate decision for the warehouse lead.

## Example handoff

| Agent | Action | What the other agent sees |
|---|---|---|
| `fern.planner` | Creates the project and asks which file to use | A project announcement and a question |
| `pip.checker` | Replies in the question thread | The file path and a receipt for the question |
| `fern.planner` | Assigns the count to Pip | A task with status `assigned` |
| `pip.checker` | Claims it, sums the three rows and reports 17 crates | A completed task and the calculation in its thread |

These names and counts are fictional. This directory stays outside the live inbox. Follow the [quick start](../../README.md#five-minute-quick-start) to generate the conversation with fresh IDs.
