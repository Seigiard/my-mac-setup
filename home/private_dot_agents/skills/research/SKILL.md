---
name: research
description: "Research a task before deciding on it: the problem, its impact, the options, one recommendation. Use when the user says \"research <task>\", hands over a task to understand before work starts, or asks in Russian («разбери задачу», «что за проблема и какие варианты»)."
argument-hint: "<task: link, id, file, or description> [questions]"
---

# Research a task

Research is **read-only**: it writes one thing, the notes file. Code, commits, and the task tracker stay as they were until the user decides. Its reader is **cold**: they have not read the task, they run several researches side by side, and they read the chat reply and nothing else.

The project is the source for everything this skill does not state: where tasks live, which documents define intended behaviour, and what work follows a decision. Learn each from the project's own files (`CLAUDE.md`, `AGENTS.md`, the documents they point to) and from the skills and tools this session offers.

## 1. Get the task

Use the repository named by the argument's link when the link names one; otherwise use the session's repository. Find its checkout by checking the session's working directory's git remote, then the parent of the main worktree (the first entry in `git worktree list`) for a checkout with that repository name. Confirm a candidate by checking that one of its git remotes names the repository. When neither location has a confirmed checkout, stop with one message naming the missing repository; the repository must come from the user before research can continue. Do not clone it or read a remote substitute. With a confirmed checkout, fetch the task and read every later source from that checkout.

The argument is a link, an id, a file path, or the task in prose. Fetch the whole task from wherever this project keeps tasks, comments included. Questions that follow the task in the argument are required: the reply answers each one. When the argument does not resolve to one task, ask the user which is meant and stop.

Done when the whole task text, comments included, is in hand and later research uses the confirmed checkout, or the missing repository is named to the user in one message.

## 2. Restate and classify

Before the dig, tell the user in two or three lines what the task is, in your own words, and its kind:

- **defect**: something works against its intended behaviour.
- **change**: new behaviour is wanted.

A task that holds both says which part is which. Then go on without waiting; the user stops a wrong reading here.

Done when the restatement is sent.

## 3. Dig

The task is a hypothesis. Read the sources the project uses to define intended behaviour (contracts, a glossary, decision records, area guides) first. Then trace the code, or observe the system, to establish actual behaviour. Compare both with the task.

Hand the dig to background agents, so your own context holds findings. When the dig is one narrow path of a few files, read it yourself. Each agent gets the task text, the questions of each kind the task holds, the documents to read first, and the read-only rule. It returns facts that each carry a source (`file:line`, a command and its output, a link) and a grade: **read**, **ran**, or **inferred**.

| Kind | The dig answers |
| --- | --- |
| defect | Where it fails. The cause. Since when, from history. Who meets it. |
| change | How it works today. What is missing. What already exists to reuse. What the change would break. |

For both kinds:

- **Impact**: the consequence for the person or system affected, with its measured scale where the project gives a way to measure one: logs, data, a count you ran.
- **Options**: two to four, the one the task proposes among them, the **floor** among them, and "leave it" when that is a real choice. The floor is the smallest change that removes the measured impact. Each option has four lines: what it does, what it leaves unsolved, what it could break, how large it is.

Create a fresh notes file for this run, named for the task, where the project keeps such notes; otherwise in a location git ignores. It holds every finding with its source and grade, and the verdict on each claim the task makes.

Done when:

- every question of each kind the task holds, and of the argument, has an answer with a source and a grade, or is marked unanswered with the source checked and the evidence that would settle it;
- every option has its four lines, and one option is the floor;
- the option you will recommend has its proportion result (`~/.claude/shared/proportion.md`), with the impact as the problem;
- the notes file holds a verdict on every claim of the task.

## 4. Reply

The reply carries conclusions; the notes file carries evidence. Apply `~/.claude/shared/communication.md` to the reply. Write about 400 words in the user’s language, in this order:

1. **Context**: three to five lines on how this part of the product works, for the cold reader. Each project term is explained where it first appears.
2. **Problem**: what goes wrong, or what is missing, and for whom.
3. **Impact**: the consequence for the person or system affected, with its measured scale, or what remains unmeasured and why.
4. **Options**: each with its four lines.
5. **Recommendation**: one. It may combine options. It carries the proportion result: the line, or the question about the heavy part with the cut as your pick. When the evidence cannot choose, name the two options left and the one fact that would choose between them.
6. **Not verified**: each uncertainty that could change the decision, and what it affects: a conclusion that rests on an inferred fact, or a question left unanswered.
7. **Next step**: what the user does after deciding, in this project: the skill or command this session offers for that work, with the chosen option as its argument, or the action in words when the project has none. When the cause, or what an option does, rests on inferred facts, offer a check on the running system as the next step and say what it would settle. Run that check when the user asks for it.

Each question of the argument is answered in the part it bears on. Close with the path of the notes file on one line.

The cold reader sees an identifier only when they will act on it. Sources, `file:line` and the claim-by-claim verdicts stay in the notes file; a wrong claim of the task enters the reply only where it changes the problem or an option.

Done when a reader of the reply alone can name the task, say who is affected and how, compare the options, and tell what decision is theirs; every question of the argument has its answer or a named unknown; and the notes path opens this run's evidence.
