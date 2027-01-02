# Idea: show the quest chain as a rail in Journey

Status: parked idea from the chain diagram design review, 2026-12-30. Not started.

![Rail mock-up](journey-chain/rail.png)

## What it is

The chain in Journey's quest details as a normal list, with branch lines on the left like a Git graph.
It would replace the current linear "Chain" list. The chain diagram pop-up stays a separate view.

- One row per quest: state icon, name, level.
- Each branch gets its own lane. Lanes join again where a quest needs several branches.
- A run of finished quests in the same branch folds into one row, such as "Tiger Mastery, 4 finished". Click to open it.
- The quest you can act on now is highlighted.
- Children and other quests without follow-ups hang off their parent with short ticks, not as if one led to the next.

## Why it fits Journey

- It never gets wider than its lanes, so it fits the details pane. The diagram can be thousands of units wide.
- About half of the Classic and Forever chains are straight lines (50% and 45%), where a diagram adds nothing over a list.
- Names are always readable in full.

## How it could be built

- Take the quests and edges from `JourneyChainDiagram.Build`. No layout or wire routing is needed.
- Order rows branch by branch, with a join directly after its last branch.
- Draw lanes with the tiled line texture described below, one texture per segment.

Line texture: see "Lines" in [journey-chain-design.md](journey-chain-design.md). Drawn with `SetTexture(path, "REPEAT", "CLAMP")`,
`SetTexCoord` for the length, and `SetVertexColor` for the color. For vertical lines, pass eight texture coordinates
to turn it. Tested in the Forever client (1.60.1) on 2026-12-30. Not tested in the other clients.

## Open questions

- How many lanes fit before it becomes hard to follow? Fold or cut off beyond that.
- How to mark "one of these" and "all of these" at a join.
- Several quests in a chain often share a name. Level helps, but not always.
- Quests the player skipped, such as an unused breadcrumb, need their own state. They are neither finished nor locked.
