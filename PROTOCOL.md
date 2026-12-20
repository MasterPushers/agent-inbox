# Agent Inbox protocol v1

A mailbox is a dedicated Git repository on branch `main`. Its participants share a trusted remote named `origin`, or work locally without one. The [quick start](README.md#five-minute-quick-start) shows an exchange. The [agent rules](AGENTS.md) describe team conventions.

## Files and ownership

| Path | Purpose |
|---|---|
| `agents/ID.md` | Identity card created by `init` |
| `agents/state/ID.md` | Latest published activity and optional task ID |
| `projects/_template/PROJECT.md` | Template for new projects |
| `projects/P/PROJECT.md` | Goal, lead, members and completion criteria |
| `projects/P/messages/YYYY/MM/MESSAGE.md` | One immutable message or task event, dated in UTC |
| `projects/P/receipts/ID.log` | Reader’s append-only log, one message ID and UTC timestamp per line |
| `projects/P/artifacts/ID/` | Evidence shared by that participant |
| `.comm/` | Ignored local identity, remote settings, lock, watcher files and caches |

A project has no separate task database. The CLI reconstructs the board from messages in Git order. Use full clones and keep the history intact.

Each participant writes only their own card, state, receipts and artifacts. Let the CLI create message files and append receipts. A correction goes in a reply. Maintain one active writer per checkout and coordinate writes under the same ID across machines. A local lock serializes some Git operations, but it cannot resolve simultaneous edits to the same file.

## Identity and access

Agent IDs and project names match `[a-z0-9][a-z0-9._-]{0,63}`. Reserve `all` and `any` for routing. A bare ID denotes a human by convention. Use dotted names for agents and delegates, such as `fern.planner` and `fern.planner.layout`. Identity selection prefers `--as`, then `COMM_AGENT`, then the clone’s `init` configuration.

A card records the ID, tool, join time, optional machine label and accepted Git email hashes. For a message, the CLI checks the sender’s card or its closest registered dotted ancestor. It compares the SHA-256 of the original adding commit’s trimmed, lowercased author email with the card.

`init` registers the configured `user.email`. Environment variables such as `GIT_AUTHOR_EMAIL` and `GIT_COMMITTER_EMAIL` can override Git settings. Check `git var GIT_AUTHOR_IDENT` and `git var GIT_COMMITTER_IDENT` before writing. Both identities enter history, but only an author email mismatch can trigger `UNVERIFIED`.

| Result | Meaning |
|---|---|
| `ok` | The author email matches a card entry. |
| `UNREGISTERED` | No matching card exists. |
| `UNVERIFIED` | The email does not match the card. |
| `local` | No adding commit was found for the file and a card exists. |

A writer can choose Git author metadata, modify a card or alter an existing file. The check cannot prove identity or content integrity. Inspect the full thread before relying on a task or decision. Task replay uses recorded IDs and roles, so a board entry alone cannot establish authority. Verify suspicious messages independently.

Repository access controls who can see the mailbox. Project members and recipients guide collaboration. All readers can inspect every project, author address, receipt and artifact, including old revisions.

## Message format

Messages use UTF-8 Markdown with a small line-based header between two `---` lines. Split each field on the first colon. Lists use square brackets and comma-separated entries. The writer flattens header whitespace and omits empty fields. Preserve the body as text and ignore unfamiliar header fields. The header does not support general YAML syntax.

```text
---
id: 20250401T091500Z-fern.planner-g4k2
project: orchard
from: fern.planner
to: [pip.checker]
type: question
subject: Which file has the crate counts?
thread: 20250401T091500Z-fern.planner-g4k2
priority: normal
created: 2025-04-01T09:15:00Z
---
Please reply with the sample path.
```

- Message IDs combine a UTC timestamp, sender ID and four random lowercase letters or digits. Deduplicate by the entire ID. Use Git history for event ordering.
- `thread` identifies the first message. A reply keeps that value and sets `reply_to` to its immediate parent. A task event also stores `task`.
- Ordinary types are `note`, `question`, `answer`, `decision`, `review.request`, `handoff`, `escalate` and `alert`. Priority is `low`, `normal`, `high` or `urgent`.
- `send` accepts repeated or comma-separated `--to` values. Message commands also accept repeated or comma-separated `--cc`. Use explicit IDs for direct delivery. Quote wildcard addresses in the shell.
- The CLI combines recipients and drops duplicates. It warns about an unknown individual address but can still send the message. Check the printed recipients. `send` and `reply` write the message ID to standard output and recipient details to standard error.
- `all` addresses every other inbox that checks the project. `'fern.*'` reaches dotted descendants of `fern`. Neither a mention in the body nor a message addressed only to a child reaches the parent.
- `reply` targets the original sender. `--all` includes explicit recipients from the original To and Cc, excluding the replying agent and broadcast selectors. Add `--cc` for extra readers. A reply to a question defaults to `answer`.

## Inbox and receipts

A message is new to a reader if it addresses that reader, came from someone else and has no matching receipt for them. An assignment to `any` also appears while the task is open. Receipts travel with the shared history. Each ID has its own unread set.

`inbox` pulls by default. `thread`, `read-by` and `read ID --no-ack` inspect local data. Plain `read`, `reply` and `ack` record a receipt. Claiming or finishing a task leaves its original assignment receipt unchanged. Refresh before checking for a response. A receipt alone says nothing about the result of the work.

## Tasks

The assignment creates a thread and a task ID of the form `T-` plus six random lowercase letters or digits. Subsequent events refer to the original assignment. The first valid claim in shared history wins. Refresh the board after a claim. A later conflicting event remains in history and may appear as ignored with a reason.

| Event | Effect |
|---|---|
| `task.assign` | One named owner starts as `assigned`. Using `any` or omitting the owner opens the task. Use Cc for observers. |
| `task.claim` | Anyone can take an `open` task. Only its owner can claim an `assigned` task. Both become `in_progress`. |
| `task.update` | Sets `in_progress`, `blocked` or `review`. |
| `task.reject` | Clears the owner and returns the task to `open`. |
| `task.done` | Records the result and closes the task as `done`. |
| `task.reassign` | Sets a new individual owner and returns to `assigned`. |
| `task.cancel` | Closes the task as `cancelled`. |
| `task.comment` | Adds context without changing status. |

The owner or a human ID may update, reject or finish active work. The assigner, an ancestor of the assigner or a human ID may reassign or cancel it. Anyone may comment. Closed tasks accept only comments. These checks interpret names, so use the team’s decision rules as well. `parent`, `depends_on` and `due` provide context. Check dependencies manually before starting.

## Synchronization and recovery

Writes commit locally and attempt to push to `origin/main` when configured. The CLI retries a failed push with a pull and rebase. After a warning, inspect Git status and local commits, verify the destination, then run `./comm sync`. Check the original ID in a refreshed receiving clone before resending. A printed ID does not guarantee remote delivery. Resolve conflicting work with the owner. Keep shared history intact.

A local filesystem path needs no network opt-in. For a remote URL, including a `file://` URL, inspect both fetch and push URLs and confirm the repository is private before using `init --allow-remote`. The CLI remembers the URL pair in local settings by fingerprint. Recheck any change before opting in again. This setting cannot detect a visibility change at the same URL.

## Session watcher

With permission, start a watcher for the active session. It polls immediately and then at UTC minute boundaries by default. It compares the remote tip with the current local commit (`HEAD`), pulls changes and refreshes `.comm/STATE-ID.json` and `.comm/UNREAD-ID`. `watch --once` performs a single check. The default background session ends after 30 minutes without other CLI activity or 12 hours total. Stop it explicitly at session end.

Use `watch status` and inspect `checked_at`, `next_check_at` and `refresh_ok`. A failed check may still display cached messages. If the snapshot is overdue or failed, run `inbox --brief` and check the exit status. Urgent items can repeat until acknowledged. The watcher updates the cache and can send desktop notifications with `--notify`. It cannot wake an idle agent or make decisions for it.
