# Work log: what makes a result important

The work log exists so the user can later show what useful work they did. «Useful» has a
definition here. It is the user's own, and every level of the log sorts results by it.

The user works on Membrane. Their mission and their current bets are in the bets file your task
names. A bet is a commitment for the month: a problem, a hypothesis, and what would count as
success.

## Four kinds of result

Every result of work on Membrane is one of these. The kind decides where it stands in a text and
how much room it gets.

**Main.** After this work something is true that changes what people get from the product or
what the user knows about a bet. There are three ways to be main:

- It moves a bet: after the work, something the bet asks for is done, or a decision about the
  bet was taken. What was learned does not move a bet by itself: knowing that a gap or a
  difficulty exists changes nothing until something is done or decided because of it. A negative
  answer moves a bet when a decision came of it: «проверили, не подошло, потому что…, поэтому
  отказались». Work in the area a bet covers does not move the bet by being there: a small fix
  to the same product surface is repair and upkeep, unless it is main in one of the other two
  ways.
- People were getting a wrong result or a wrong action and did not know it: the product behaved
  wrongly and looked right. They saw what was not theirs to see, an action landed on the wrong
  target, a condition they set was dropped without a word, they were told nothing was needed when
  something was. This is main when it was observed in the live product. The people are companies
  that order work in Membrane, operators who run it, and agents that work through the terminal or
  MCP; the three count the same.
- People can now do something they could not do before.

**Improvement.** After this work something is faster or more reliable than it was before, and a
number before and a number after show it. An improvement moves the norm itself. It does not
matter whom it serves: the team that builds Membrane, an operator, a client. A number with no
«before» is not an improvement: an amount of code removed tells how much was done, and says
nothing about what became faster or more reliable.

**Repair and upkeep.** Something broke in a way everyone could see as broken (a page failed, a
load stopped, a tool did not start) and now works as it always should have. Nobody got anything
new and nobody was misled. Clean-up with no measured effect, small fixes, and a risk that was
closed before it ever fired are of this kind too. That a breakage happened in the live product,
or that numbers come with it, does not lift it: a repair is a repair.

**Outside Membrane.** The user's own tools, the home server, personal projects. They are not
compared with Membrane work and have their own place in each text.

Almost all of this work is small: a feature added to a tool, a setting, a fix, a clean-up, a
measurement that got better. A new ability in a tool or a number before and after does not make
it more than small. It is told together, as what the time went to.

A result outside Membrane stands on its own only when it replaced the ground the user works on:
the system under their work is a different one now, or a whole way of doing their work was
rebuilt, so that their working day runs differently from before. An addition to what was already
there, however useful, is not that.

What is not a result for Membrane is not a result here either: a defect that was only noticed or
reported to someone else, with nothing done about it, is left out.

## What is not a result

The log is about work done. A defect that was only noticed, with no work on it and no decision
about it, is not a result: it lives in its issue in the tracker, and the log leaves it out.

A finding with no fix is a result only when something followed from it in the work: a decision
was taken, a plan was changed, an approach was dropped or chosen. Then the text tells the finding
together with what followed, because what followed is the result. A finding after which nothing
changed is an observation, and the log leaves it out, also when it concerns a bet: that a
difficulty or a gap was seen says nothing about what was done. A risk that was found and still
stands, with no decision on it, is not a result either: it lives in its issue.

## Caveats

A text says what was done and what is true now. What was not checked, not measured or not
confirmed is left unsaid. The way to stay true without a caveat is to claim exactly as much as is
true: say what was done, and do not say what it achieved when that is not known. «Убрал секреты
из истории агентов» needs no caveat; «закрыл утечку секретов» would.

## What does not decide the kind

The amount of activity: how many PRs, issues, lines, days or sessions. How long the work ran. How
striking a number looks. How much the daily notes wrote about it.
