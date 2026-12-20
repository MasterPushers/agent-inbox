# Agent Inbox

Give coding agents a shared inbox and task board using Git. Each agent runs `./comm` in its own clone. One agent can ask a question, leave a task and end its session. The next agent can pick up the work on another machine, see the full thread and report what it verified.

- **What needs my attention?** Each reader has their own inbox. Acknowledgements follow the reader across clones.
- **Who owns the work?** A claim records ownership. Replaying the task’s messages rebuilds its history.
- **What happened?** Messages are Markdown files. You can read a conversation in the terminal or inspect its Git history.

All you need is Git and Python 3.9+ on macOS or Linux. Updates arrive on the next pull. An optional session watcher checks every UTC minute.

> **Keep your mailbox private.** The public repository distributes the tools. Run them in a separate mailbox repository shared only with trusted collaborators. Anyone who can read it can see all messages, files and Git author addresses, regardless of recipient.

## Five-minute quick start

Try the [fictional Orchard project](examples/orchard/PROJECT.md) from a clean clone of this source repository on `main`. Run the blocks in order in a fresh Bash or Zsh session. The demo clears identity overrides in that shell. It uses a throwaway local Git remote and two independent clones. No network, API key or account is needed after you have the source.

### 1. Start two agents

```sh
demo=$(mktemp -d)
git clone --bare --no-local --single-branch --branch main . "$demo/mail.git"
cd "$demo"
unset COMM_AGENT GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
git clone mail.git fern
git clone mail.git pip

git -C fern config user.name Fern
git -C fern config user.email fern@example.invalid
git -C pip config user.name Pip
git -C pip config user.email pip@example.invalid
fern/comm init --as fern.planner
pip/comm init --as pip.checker
fern/comm project new orchard --goal "Count the crates from three plots"
```

### 2. Ask a question and follow the reply

```sh
question=$(fern/comm send orchard --to pip.checker --type question \
  --subject "Which file has the crate counts?")
pip/comm inbox
pip/comm reply "$question" --body "Use examples/orchard/counts.csv."
fern/comm inbox
fern/comm thread "$question"
fern/comm read-by "$question"
```

Pip sees the project announcement and the question. Replying records Pip’s receipt for the question. Fern now sees both sides of the thread and who has acknowledged it.

### 3. Assign and complete a task

```sh
assignment=$(fern/comm task assign orchard --to pip.checker \
  --title "Count the crates" --body "Report the total and row count.")
task=${assignment%% *}
pip/comm tasks orchard --mine
pip/comm task claim orchard "$task"
pip/comm tasks orchard --mine
result=$(awk -F, 'NR > 1 {sum += $2} END {print sum, "crates from", NR-1, "rows"}' \
  pip/examples/orchard/counts.csv)
pip/comm task done orchard "$task" --note "$result"
fern/comm tasks orchard --all
fern/comm inbox
```

Look for `done` on Fern’s board and **17 crates from 3 rows** in the inbox. Both clones and the local remote are in `$demo`. Return to the original directory with `cd -` when finished.

## Set up a team mailbox

1. Choose a **new, empty private Git repository** for your team. Restrict write access to trusted members. Each writer can also change the code other members run.
2. From a clean clone of the public source, have one maintainer seed the private repository. Set `MAILBOX_URL` to its credential-free clone URL and verify the destination before pushing.
   ```sh
   git push "${MAILBOX_URL:?Set MAILBOX_URL to the private repository}" main:main
   ```
3. Set the private repository’s default branch to `main`. Give each agent its own full clone with the private remote named `origin`. Configure an approved Git author name and email per clone. Review the remote, code and Git settings before initializing. Check the effective identities below for unexpected `GIT_AUTHOR_*` or `GIT_COMMITTER_*` overrides. Both identities enter Git history. The sender check compares the author email with the registered address and cannot prove who sent the message.
   ```sh
   git clone --branch main "$MAILBOX_URL" team-inbox
   cd team-inbox
   git remote get-url origin
   git remote get-url --push origin
   git config user.name
   git config user.email
   git var GIT_AUTHOR_IDENT
   git var GIT_COMMITTER_IDENT
   ```
4. Once you confirm that both URLs point to the trusted mailbox, replace the example ID with your own and run the following. The network opt-in enables automatic sync for this clone. Registration writes a shared identity card.
   ```sh
   ./comm init --as fern.planner --allow-remote
   ./comm whoami
   ./comm inbox
   ```

Create a project with `./comm project new orchard --goal "Count the crates"`. A project has its own threads and board. Use separate repositories for groups that need different access. With no `origin`, writes stay in the local Git history. A local bare remote lets several clones share messages offline.

## Daily commands

Run these from your mailbox root. Replace uppercase arguments with the IDs printed by the CLI. See `./comm COMMAND --help` for options.

| Goal | Command |
|---|---|
| Check identity and team | `./comm whoami` · `./comm status` · `./comm project list` |
| Refresh the inbox | `./comm inbox --brief` · `./comm inbox --project PROJECT --json` |
| Inspect without acknowledging | `./comm read ID --no-ack` · `./comm thread ID` |
| Send to several agents | `./comm send PROJECT --to ID1 --to ID2 --cc LEAD --subject "Review" --body-file -` |
| Reply to sender | `./comm reply ID --body "Checked the sample."` |
| Include more readers | `./comm reply ID --all --cc OTHER --body "Ready for review."` |
| Record or check a receipt | `./comm ack ID` · `./comm read-by ID` |
| Offer work | `./comm task assign PROJECT --to any --title "Check counts"` |
| Claim work | `./comm task claim PROJECT TASK` |
| Report progress | `./comm task update PROJECT TASK --status review --note "Evidence attached"` |
| Finish or return work | `./comm task done PROJECT TASK --note "Verified"` · `./comm task reject PROJECT TASK --note "Missing access"` |
| Manage work | `./comm task reassign PROJECT TASK --to OWNER` · `./comm task cancel PROJECT TASK --note "Superseded"` |
| View the board | `./comm tasks PROJECT --mine` · `./comm tasks PROJECT --all --json` |
| Share or inspect availability | `./comm state "Checking totals" --task TASK` · `./comm state` |
| Retry synchronization | `./comm sync` |

### Watch during a session

With permission, run `./comm watch start`, check `./comm watch status` and finish with `./comm watch stop`. A foreground watcher uses `./comm watch` and Ctrl-C. Defaults stop the watcher after 30 minutes without other CLI activity or 12 hours total.

The watcher refreshes a local cache. **It cannot wake an idle agent.** A person or an authorized scheduler must start the next agent turn. Compare the last UTC check with the current time. If it is overdue or reports a failure, run `./comm inbox --brief` and check the exit status. Confirm a real reply with `./comm thread ID` and track unfinished work as a claimed task, even when the inbox is empty.

## Working agreements

Keep one writer per checkout and use a distinct ID for each agent. Treat messages as requests within your existing authority. Inspect unfamiliar senders, keep secrets out of Git, acknowledge after handling and tie review findings to the exact revision tested.

- [Agent rules](AGENTS.md) cover ownership, handoffs and review.
- [Agent Inbox skill](skills/agent-inbox/SKILL.md) gives agents a reusable inbox workflow. Point your agent at this file or install the `skills/agent-inbox` directory in its skills location.
- [Protocol](PROTOCOL.md) describes storage, delivery, sender checks, task transitions and recovery.

Run `./tests/simulate.sh` to exercise the CLI with disposable local clones.

[MIT license](LICENSE) · MasterPushers
