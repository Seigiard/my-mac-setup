// Reads the words of one simple shell command, as far as text alone allows.

type Word = { text: string; /** False when the shell would substitute a value this reader lacks. */ known: boolean };

export type Variables = Map<string, string>;

/** Shell syntax that may stand before a command. */
const SYNTAX_PREFIXES = [
  /^\\\n\s*/,
  /^#[^\n]*(?:\n\s*|$)/,
  /^[({!]\s*/,
  /^(?:if|then|elif|else|while|until|do)\s+/,
  /^[A-Za-z_][A-Za-z0-9_]*=(?:"[^"]*"|'[^']*'|[^\s"';&|]*)\s+/,
  /^time\s+/,
];

/** Programs that run the command named after them, and so skip shell functions. */
const LAUNCHER = /^(?:sudo|doas|command|exec|nohup|setsid|env|nice|g?xargs|g?timeout|busybox)\s+/;

const LAUNCHER_WORD = /^(?:-\S+|\d\S*|\w+=\S*)\s+/;

/** A launcher's option that takes the next word, unless that word is a command the guards read. */
const LAUNCHER_VALUE = /^-[InPLdsugk]\s+(?!-|rm\s|mv\s)\S+\s+/;

const VARIABLE = /^\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))/;

/** The command without the syntax and assignments before it. */
export function typedCommandOf(segment: string): string {
  let rest = segment.trim();

  while (true) {
    const prefix = SYNTAX_PREFIXES.find((candidate) => candidate.test(rest));

    if (prefix === undefined) return rest;

    rest = rest.replace(prefix, "");
  }
}

/** The command that runs in the end, behind any program that launches it. */
export function commandOf(segment: string): string {
  let command = typedCommandOf(segment);

  // `command -v rm` asks about rm and runs nothing.
  while (LAUNCHER.test(command) && !/^command\s+-[vV]\s/.test(command)) {
    let rest = command.replace(LAUNCHER, "");

    while (LAUNCHER_WORD.test(rest)) {
      rest = rest.replace(LAUNCHER_VALUE.test(rest) ? LAUNCHER_VALUE : LAUNCHER_WORD, "");
    }

    command = typedCommandOf(rest);
  }

  return command;
}

/** The words without redirections, with quotes removed and known variables filled in. */
export function wordsOf(command: string, variables: Variables): Word[] {
  const words: Word[] = [];
  let text = "";
  let known = true;
  let open = false;
  let quote = "";
  let redirecting = false;

  const push = (): void => {
    if (open && !redirecting) words.push({ text, known });

    if (open) redirecting = false;
    text = "";
    known = true;
    open = false;
  };

  for (let index = 0; index < command.length; index += 1) {
    const character = command[index];

    if (quote === "'") {
      if (character === "'") quote = "";
      else text += character;
      continue;
    }

    if (character === "\\") {
      const next = command[index + 1] ?? "";
      index += 1;

      if (next === "\n") continue;
      text += next;
      open = true;
      continue;
    }

    if (character === "$" || character === "`") {
      const name = command.slice(index).match(VARIABLE);
      const value = name === null ? undefined : variables.get(name[1] ?? name[2]);
      open = true;

      if (name === null || value === undefined) known = false;

      // A substitution can hold spaces and quotes, so nothing after it is readable.
      if (name === null && (character === "`" || command[index + 1] === "(" || command[index + 1] === "{")) {
        push();

        return words;
      }

      text += value ?? "";
      index += name === null ? 0 : name[0].length - 1;
      continue;
    }

    if (quote === '"') {
      if (character === '"') quote = "";
      else text += character;
      continue;
    }

    if (character === "'" || character === '"') {
      quote = character;
      open = true;
      continue;
    }

    if (/\s/.test(character)) {
      push();

      if (character === "\n") return words;
      continue;
    }

    if (character === ")" || (character === "#" && !open)) {
      push();

      return words;
    }

    if (character === "<" || character === ">") {
      // A file descriptor, or the first half of `&>`, belongs to the operator.
      if (/^(?:\d+|&)$/.test(text)) open = false;
      push();
      redirecting = true;

      while (/[<>&|]/.test(command[index + 1] ?? "")) index += 1;

      if (command[index + 1] === "(") return words;
      continue;
    }

    text += character;
    open = true;
  }

  push();

  return words;
}
