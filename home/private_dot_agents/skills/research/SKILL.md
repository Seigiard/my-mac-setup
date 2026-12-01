---
name: research
description: "Research a task before any work on it: read the task and the code, change nothing, and reply with the problem, its impact, the options and one recommendation. Use when the user says \"research <task>\", hands over an issue, a ticket, a backlog entry or a described problem to understand before deciding, or asks in Russian («разбери задачу», «что за проблема и какие варианты»)."
argument-hint: "<task: link, id, file, or description> [questions]"
---

# Research a task

Research is read-only and ends in a decision the user makes. Its reader is **cold**: they have not read the task, they run several researches side by side, and they read the chat reply and nothing else.

The project is the source for everything this skill does not state: where tasks live, which documents govern, and what work follows a decision. Learn each from the project's own files (`CLAUDE.md`, `AGENTS.md`, the documents they point to) and from the skills and tools this session offers.

## 1. Get the task

The argument is a link, an id, a file path, or the task in prose. Fetch the whole task from wherever this project keeps tasks, comments included. Questions that follow the task in the argument are required: the reply answers each one.

Done when the whole task text is in hand, or the user has been asked which task is meant.

## 2. Restate and classify

Before the dig, tell the user in two or three lines what the task is, in your own words, and its kind:

- **defect**: something works against its intended behaviour.
- **change**: new behaviour is wanted.

A task that holds both says which part is which. Then go on without waiting; the user stops a wrong reading here.

Done when the restatement is sent.

## 3. Dig

The task is a hypothesis. Authority runs governing documents → code → task, so read what the project names as governing (contracts, a glossary, decision records, area guides) before the code.

Hand the dig to background agents so your own context holds findings; read a narrow path yourself. Each agent gets the task text, its kind, and the questions of that kind, and returns facts that each carry a source (`file:line`, a command and its output, a link) and a grade: read, ran, or inferred.

| Kind | The dig answers |
| --- | --- |
| defect | Where it fails. The cause. Since when, from history. Who meets it. |
| change | How it works today. What is missing. What already exists to reuse. What the change would break. |

For both kinds:

- **Impact** is a number where the project gives a way to measure one: logs, data, a count you ran. Otherwise the impact is stated as unmeasured.
- **Options**: two to four, the one the task proposes among them, and "leave it" when that is a real choice. Each option has four lines: what it does, what it leaves unsolved, what it could break, how large it is.

Write the notes file: every finding with its source, and the verdict on each claim the task makes. Put it where the project keeps such notes; otherwise in a location git ignores. It stays uncommitted.

Done when every question of the kind and of the argument has a sourced answer or is marked unverified, and every option has its four lines.

## 4. Reply

The reply carries conclusions; the notes file carries evidence. Write it in the language the user is addressed in, in plain words, in about 400 words, in this order:

1. **Context**: three to five lines on how this part of the product works, for a reader who has never seen it. Each project term is explained where it first appears.
2. **Problem**: what goes wrong, or what is missing, and for whom.
3. **Impact**: the number, or "unmeasured" with the reason.
4. **Options**: each with its gains, its costs, and what it could break.
5. **Recommendation**: one. It may combine options. When the evidence cannot choose, name the two options left and the one fact that would choose between them.
6. **Not verified**: each conclusion that rests on reading alone, and each question the dig did not reach.
7. **Next step**: see below.

Close with the path of the notes file on one line.

An identifier appears in the reply only when the user will act on it. Sources, `file:line` and the claim-by-claim verdicts stay in the notes file; a wrong claim of the task enters the reply only where it changes the problem or an option.

**Next step.** Name what the user does after deciding, in this project: the skill or command this session offers for that work, with the chosen option as its argument, or the action in words when the project has none. When confidence in the cause, or in what an option does, is low, offer a check on the running system as the next step and say what it would settle. Run that check when the user asks for it.

Done when the reply holds all seven parts and the notes file exists at the path it names.

## Read-only

Research writes one thing: the notes file. Code, commits, and the task tracker stay as they were until the user decides.
