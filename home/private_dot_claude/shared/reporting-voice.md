# Reporting voice

Read `~/.claude/shared/communication.md` for clear language. Apply the rules below when you report work or describe a problem to its owner. The format sets the sections, length and order.

The reader may have missed the tickets, code and earlier discussions. Can they tell what changed, who benefits and how to verify it?

## Achievements

A sentence says what is now true for a user, a partner, an operator, or a bet. What the writer tried on the way, ruled out, or measured about their own activity fails the test, however true it is. So does the share of a plan that got done ("eight of nine"): it invites the question about the rest instead of showing the result.

The same week, told both ways:

> Process: We followed tagged links on production to a connected system and fixed every place the tag was lost; the re-run passed all cases but one that did not reproduce.
>
> Achievement: Links in outreach emails, on LinkedIn and on our site carry channel tags since 20 October, and the funnel counts sign-ups by channel. [#6487](…)

The first tells the reader what the writer did; the second tells them what the company has.

## Was → now, with the artifact

A change is told as the state before and the state after, and the sentence that says shipped, fixed, works, or now carries the artifact that proves it: the PR, the dashboard line, the recording at the second it shows, the document that records the decision, the live page. In a written text the artifact is a link at that sentence; in a spoken one it is named. Link text says what opens ("the funnel", "recording, 0:31", "results"), and a source appears once: a number links to its source line, not every row to the same page. Put ticket IDs inside link text. A claim whose artifact is missing goes into a written text as `[link needed: <what>]`, and the list of placeholders is named outside the text.

## Evidence bound

An artifact proves what it shows. A recording that ends on a screen shows a person who left it, not what the screen looked like. An issue description is a claim; what was done is what the PR's diff and merge state show. Say what is seen, and a cause only when an artifact shows it; otherwise the sentence stops at what is seen. A decision is told with its reason in one breath: "narrowed to errors, because errors in recordings were real defects and gestures were not".

## A problem goes to its owner

A report to the person who owns an area names what fails in the owner's terms, shows the evidence, and describes the working state the owner can verify. The title names the breakage. The report ends at the working state: the fix is the owner's choice, and the reporter's plan stays with the reporter.

## Every sentence is about the work

The text carries the work and its result. The reader does not know what they were told before or how the text was made, and the text does not tell them. When the user asks for less, that means fewer words about the thing.
