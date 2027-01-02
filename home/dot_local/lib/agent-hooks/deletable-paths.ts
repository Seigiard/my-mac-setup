// The places whose contents an agent may remove, and how.
//
// Listed rather than excluded: removal is permanent at once or after two days
// in ~/.scratchpad, so a place nobody thought of has to be refused, not lost.
// Home is spelled `~` here, so a home that sits under a temporary directory
// does not inherit that directory's permission.

const KEPT = [
  // Contents of one project or one Documents folder, never the folder itself.
  /^~\/(?:Projects|Documents)\/[^/]+\/./,
  /^~\/\.herdr\/worktrees\/[^/]+\/[^/]+\/./,
  /^~\/\.t3\/worktrees\/[^/]+\/[^/]+\/./,
  // What agents and their tools write for themselves.
  /^~\/(?:\.claude\/artifacts|\.local\/state\/revmux\/tasks|\.cache|\.scratchpad)\/./,
];

const TEMPORARY = [
  // Other live agents work under claude-<uid>/-<project>/<session>.
  /^(?:\/private)?\/(?:var\/)?tmp\/(?!claude-\d+(?:$|\/-[^/]+(?:\/[^/]+)?$))./i,
  /^(?:\/private)?\/var\/folders\/.+\/T\/./,
];

/** Personal files with no Git history behind them, so even one file is moved and never deleted. */
export function isMoveOnly(path: string): boolean {
  return path.startsWith("~/Documents/");
}

export const REMOVABLE_SUMMARY =
  "inside one project in ~/Projects, one folder in ~/Documents, a Herdr or T3 worktree, a temporary directory, or agents' own work files";

/** Takes a normalized absolute path whose home directory is spelled `~`. */
export function removalOf(path: string): "delete" | "keep" | "refuse" {
  if (TEMPORARY.some((place) => place.test(path))) return "delete";

  return KEPT.some((place) => place.test(path)) ? "keep" : "refuse";
}
