#!/usr/bin/env bash
# Daily cleanup, run by launchd (com.andrew.morning-cleanup): stale .omc
# runtime state, idle worktrees and branches of ~/Projects repositories,
# Claude Code projects idle past a month, Claude
# Code, Pi and OpenCode sessions idle past one shared retention threshold,
# agent run directories idle past a month, and the space those OpenCode
# deletions free in opencode.db.
# Idempotent per calendar day via a stamp file, so RunAtLoad + wake coalescing
# can all fire without triple-running.
set -uo pipefail

STATE_DIR="$HOME/.local/state/morning-cleanup"
STAMP="$STATE_DIR/last-run"
LOG="$STATE_DIR/cleanup.log"
TRASH="$HOME/.scratchpad"
TRASH_MAX_AGE_DAYS="${MORNING_CLEANUP_TRASH_MAX_AGE_DAYS:-2}"
SESSION_MAX_AGE_DAYS="${MORNING_CLEANUP_SESSION_MAX_AGE_DAYS:-90}"
PROJECT_MAX_AGE_DAYS="${MORNING_CLEANUP_PROJECT_MAX_AGE_DAYS:-30}"
ARTIFACT_MAX_AGE_DAYS="${MORNING_CLEANUP_ARTIFACT_MAX_AGE_DAYS:-30}"
OPENCODE_DB_RECLAIM_MB="${MORNING_CLEANUP_OPENCODE_DB_RECLAIM_MB:-1024}"
BRANCH_GRACE_DAYS="${MORNING_CLEANUP_BRANCH_GRACE_DAYS:-1}"
WORKTREE_IDLE_DAYS="${MORNING_CLEANUP_WORKTREE_IDLE_DAYS:-7}"
BACKUP_MAX_AGE_DAYS="${MORNING_CLEANUP_BACKUP_MAX_AGE_DAYS:-30}"
CLAUDE_PROJECTS="$HOME/.claude/projects"
PI_SESSIONS="$HOME/.pi/agent/sessions"
ARTIFACTS="$HOME/.claude/artifacts"
OPENCODE_DB="$HOME/.local/share/opencode/opencode.db"
# launchd starts this with /usr/bin:/bin:/usr/sbin:/sbin. Appended, so tools
# already on PATH win while scheduled jobs can still find installed CLIs.
PATH="$PATH:$HOME/.local/share/mise/shims:/usr/local/bin:/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin"
today=$(date +%Y-%m-%d)

mkdir -p "$STATE_DIR" "$TRASH"
[[ -f "$STAMP" && "$(cat "$STAMP")" == "$today" ]] && exit 0

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG"; }

omc_count=0
wt_count=0
br_count=0
trash_count=0
project_count=0
claude_count=0
pi_count=0
oc_count=0
artifact_count=0
idle_wt_count=0
backup_pruned_count=0
oc_db_report=""

# 0) Purge trash entries older than the age threshold (default 2 days). ctime
# is keyed to the moment the entry was moved into the trash (rename updates
# it), not its original mtime, so fresh moves keep an undo window. ctime cannot
# be backdated, so the aged-removal half of this contract has no local test;
# morning_cleanup_test.sh 002 owns the keep half.
trash_candidates() {
  find "$TRASH" -mindepth 1 -maxdepth 1 -ctime "+$TRASH_MAX_AGE_DAYS" 2>/dev/null
}
while IFS= read -r entry; do
  if rm -rf "$entry"; then
    log "purged trash: $entry"
    trash_count=$((trash_count + 1))
  fi
done < <(trash_candidates)

# 1) .omc runtime state in project checkouts. Files touched in the last 12h
# can belong to a live OMC run — leave those dirs alone.
while IFS= read -r dir; do
  if [[ -n "$(find "$dir" -type f -mmin -720 -print -quit 2>/dev/null)" ]]; then
    log "skip (recently active): $dir"
    continue
  fi
  if mv "$dir" "$TRASH/omc-$(date +%s)-$RANDOM"; then
    log "trashed: $dir"
    omc_count=$((omc_count + 1))
  fi
done < <(find "$HOME/Projects" -maxdepth 3 -type d -name .omc 2>/dev/null)

# 2+3) Idle linked worktrees and local branches whose work already reached the
# default branch on origin, in every repository checked out at ~/Projects/<name>.
# Herdr worktrees under ~/.herdr/worktrees and nested Claude Code worktrees are
# found by `worktree list`; the main checkout is never a candidate.
# A branch counts as merged when its tip is an ancestor of origin's default
# branch, or when GitHub reports a merged pull request whose head is the local
# tip or contains it: a squash merge leaves no ancestor link. A branch whose
# ref moved within the grace period (default 1 day) stays, so a new Herdr
# worktree with no commits yet, whose tip is still an ancestor, is not removed.
# A worktree neither idle nor in use goes only with a merged branch and a clean status,
# and plain `worktree remove` also refuses untracked files and locked checkouts.
# A branch still checked out in any worktree stays. `branch -D` is used because
# `-d` compares against HEAD or the upstream, not origin's default branch, and
# refuses squash-merged work.
# Idle worktrees are backed up before forced removal. Their activity proxy reads
# only Git metadata and status-listed files, not ignored build output.
git_repos() {
  local dir common
  for dir in "$HOME/Projects"/*/; do
    common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || continue
    [[ "$common" == */.git ]] && printf '%s\n' "${common%/.git}"
  done | sort -u
}

github_repo() {
  local url
  url=$(git -C "$1" config --get remote.origin.url) || return 0
  [[ "$url" =~ github\.com[:/]([^/]+)/([^/]+)$ ]] || return 0
  printf '%s/%s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]%.git}"
}

# Days since the branch ref last moved: its newest reflog entry, or the tip's
# commit date when the reflog is gone.
branch_age_days() {
  local repo=$1 branch=$2 stamp
  stamp=$(git -C "$repo" reflog show -1 --date=unix --format=%gd "refs/heads/$branch" 2>/dev/null)
  stamp=${stamp##*@\{}
  stamp=${stamp%\}}
  [[ "$stamp" =~ ^[0-9]+$ ]] || stamp=$(git -C "$repo" log -1 --format=%ct "refs/heads/$branch")
  echo $((($(date +%s) - stamp) / 86400))
}

branch_merged() {
  local repo=$1 branch=$2 base=$3 gh_repo=$4 tip heads head
  tip=$(git -C "$repo" rev-parse --verify --quiet "refs/heads/$branch^{commit}") || return 1
  git -C "$repo" merge-base --is-ancestor "$tip" "$base" 2>/dev/null && return 0
  [[ -n "$gh_repo" ]] || return 1
  if ! heads=$(gh pr list -R "$gh_repo" --state merged --head "$branch" \
    --json headRefOid --jq '.[].headRefOid' 2>>"$LOG"); then
    log "gh pr list failed: $gh_repo $branch"
    return 1
  fi
  while IFS= read -r head; do
    [[ -n "$head" ]] || continue
    [[ "$head" == "$tip" ]] && return 0
    git -C "$repo" merge-base --is-ancestor "$tip" "$head" 2>/dev/null && return 0
  done <<<"$heads"
  return 1
}

# Linked worktrees only: `worktree list` always prints the main one first.
linked_worktrees() {
  git -C "$1" worktree list --porcelain | awk '
    function emit() {
      if (path != "" && n > 1) print path "\t" branch "\t" locked
    }
    /^worktree / { emit(); path = substr($0, 10); branch = ""; locked = 0; n++ }
    /^branch refs\/heads\// { branch = substr($0, 19) }
    /^locked/ { locked = 1 }
    END { emit() }'
}

mtime_epoch() {
  stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null
}

worktree_idle() {
  local wt=$1 admin status_file entry relative parent newest=0 stamp now
  admin=$(git -C "$wt" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  status_file=$(mktemp "${TMPDIR:-/tmp}/morning-cleanup-status.XXXXXX") || return 1
  for file in "$admin/index" "$admin/HEAD" "$admin/logs/HEAD"; do
    [[ -e "$file" ]] || continue
    stamp=$(mtime_epoch "$file") || continue
    ((stamp > newest)) && newest=$stamp
  done
  if ! GIT_OPTIONAL_LOCKS=0 git -C "$wt" status --porcelain -z --untracked-files=all >"$status_file" 2>>"$LOG"; then
    rm -f "$status_file"
    return 1
  fi
  while IFS= read -r -d '' entry; do
    relative=${entry:3}
    if [[ -e "$wt/$relative" ]]; then
      stamp=$(mtime_epoch "$wt/$relative") || continue
      ((stamp > newest)) && newest=$stamp
    else
      parent="$wt/$(dirname "$relative")"
      if [[ -d "$parent" ]]; then
        stamp=$(mtime_epoch "$parent") || continue
        ((stamp > newest)) && newest=$stamp
      else
        now=$(date +%s)
        ((now > newest)) && newest=$now
      fi
    fi
    if [[ "${entry:0:2}" == *R* || "${entry:0:2}" == *C* ]]; then
      IFS= read -r -d '' relative || :
      if [[ -e "$wt/$relative" ]]; then
        stamp=$(mtime_epoch "$wt/$relative") || continue
        ((stamp > newest)) && newest=$stamp
      fi
    fi
  done <"$status_file"
  rm -f "$status_file"
  now=$(date +%s)
  ((now - newest >= WORKTREE_IDLE_DAYS * 86400))
}

worktree_has_live_cwd() {
  local wt=$1 line cwd
  while IFS= read -r line; do
    [[ "$line" == n* ]] || continue
    cwd=${line#n}
    [[ "$cwd" == "$wt" || "$cwd" == "$wt/"* ]] && return 0
  done <<<"$worktree_cwds"
  return 1
}

worktree_has_registered_child() {
  local wt=$1 repo=$2 child branch locked
  while IFS=$'\t' read -r child branch locked; do
    [[ "$child" == "$wt/"* ]] && return 0
  done < <(linked_worktrees "$repo")
  return 1
}

worktree_has_unbackable_nested_changes() {
  local wt=$1 line path submodules marker nested_root nested_rel
  if ! submodules=$(git -C "$wt" submodule status --recursive 2>>"$LOG"); then
    log "skip worktree: cannot inspect submodules: $wt"
    return 0
  fi
  while IFS= read -r line; do
    if [[ -n "$line" && "${line:0:1}" != "-" ]]; then
      log "skip worktree with populated submodule: $wt/${line#* }"
      return 0
    fi
  done <<<"$submodules"
  while IFS= read -r -d '' path; do
    path=${path%/}
    while IFS= read -r -d '' marker; do
      nested_root=${marker%/.git}
      nested_rel=${nested_root#"$wt"/}
      if git -C "$wt" check-ignore -q -- "$nested_rel"; then
        continue
      fi
      log "skip worktree with embedded repository: $wt/$nested_rel"
      return 0
    done < <(find "$wt/$path" \( -type d -o -type f \) -name .git -print0)
  done < <(git -C "$wt" ls-files --others --exclude-standard --directory -z 2>>"$LOG")
  return 1
}

worktree_needs_backup() {
  local wt=$1 status head
  status=$(git -C "$wt" status --porcelain 2>>"$LOG") || return 0
  [[ -n "$status" ]] && return 0
  git -C "$wt" symbolic-ref -q HEAD >/dev/null 2>&1 && return 1
  head=$(git -C "$wt" rev-parse HEAD 2>/dev/null) || return 0
  [[ -z "$(git -C "$wt" for-each-ref --contains "$head" --format='%(refname)' refs/heads refs/remotes 2>/dev/null)" ]]
}

backup_worktree() {
  local wt=$1 repo=$2 name ref index tree commit head
  head=$(git -C "$wt" rev-parse HEAD 2>>"$LOG") || return 1
  name="$(basename "$repo")-$(printf '%s' "${wt#"$repo"/}" | LC_ALL=C sed 's/[^a-zA-Z0-9_-]/-/g; s/--*/-/g; s/^-//; s/-$//')"
  name=${name:-worktree}
  ref="refs/backup/worktrees/$name"
  git -C "$repo" check-ref-format "$ref" || return 1
  index=$(mktemp "${TMPDIR:-/tmp}/morning-cleanup-index.XXXXXX") || return 1
  if ! GIT_INDEX_FILE="$index" git -C "$wt" read-tree "$head" 2>>"$LOG" ||
    ! GIT_INDEX_FILE="$index" git -C "$wt" add -A 2>>"$LOG" ||
    ! tree=$(GIT_INDEX_FILE="$index" git -C "$wt" write-tree 2>>"$LOG") ||
    ! commit=$(git -C "$repo" -c user.name='Morning cleanup' -c user.email='morning-cleanup@localhost' \
      commit-tree "$tree" -p "$head" -m "Backup of worktree $wt" 2>>"$LOG") ||
    ! git -C "$repo" update-ref "$ref" "$commit" "" 2>>"$LOG"; then
    log "backup failed; kept worktree: $wt"
    rm -f "$index"
    return 1
  fi
  rm -f "$index"
  log "backed up worktree: $wt -> $ref"
}

remove_worktree() {
  local wt=$1 repo=$2
  worktree_has_unbackable_nested_changes "$wt" && return 1
  if worktree_needs_backup "$wt"; then
    backup_worktree "$wt" "$repo" || return 1
  fi
  if git -C "$repo" worktree remove --force "$wt" 2>>"$LOG"; then
    log "removed idle worktree: $wt"
    idle_wt_count=$((idle_wt_count + 1))
  fi
}

prune_worktree_backups() {
  local repo=$1 line ref commit stamp now
  now=$(date +%s)
  while IFS=' ' read -r ref commit; do
    [[ -n "$ref" ]] || continue
    stamp=$(git -C "$repo" show -s --format=%ct "$commit" 2>/dev/null) || continue
    if ((now - stamp > BACKUP_MAX_AGE_DAYS * 86400)) &&
      git -C "$repo" update-ref -d "$ref" "$commit" 2>>"$LOG"; then
      log "pruned worktree backup: $ref"
      backup_pruned_count=$((backup_pruned_count + 1))
    fi
  done < <(git -C "$repo" for-each-ref --format='%(refname) %(objectname)' refs/backup/worktrees)
}
have_gh=1
command -v gh >/dev/null 2>&1 || {
  have_gh=0
  log "skip squash-merge check: gh not found"
}

cleanup_repo() {
  local repo=$1 base="" gh_repo="" merged="" checked_out branch wt locked can_check_branches=0
  if git -C "$repo" config --get remote.origin.url >/dev/null; then
    base=$(git -C "$repo" symbolic-ref --quiet --short refs/remotes/origin/HEAD) || base=origin/main
    GIT_TERMINAL_PROMPT=0 git -C "$repo" fetch --quiet origin "${base#origin/}" 2>>"$LOG" ||
      log "fetch failed: $repo — comparing against stale $base"
    if git -C "$repo" rev-parse --verify --quiet "$base^{commit}" >/dev/null; then
      can_check_branches=1
      ((have_gh)) && gh_repo=$(github_repo "$repo")
      while IFS= read -r branch; do
        [[ "$branch" == "${base#origin/}" ]] && continue
        (($(branch_age_days "$repo" "$branch") < BRANCH_GRACE_DAYS)) && continue
        branch_merged "$repo" "$branch" "$base" "$gh_repo" && merged+="$branch"$'\n'
      done < <(git -C "$repo" for-each-ref --format='%(refname:strip=2)' refs/heads)
    else
      log "skip merged-branch cleanup: $repo has no $base"
    fi
  fi

  # Innermost paths sort first so removing a parent cannot strand a child.
  while IFS=$'\t' read -r wt branch locked; do
    [[ "$locked" == 1 ]] && continue
    if worktree_has_registered_child "$wt" "$repo"; then
      log "skip worktree containing registered worktree: $wt"
      continue
    fi
    if ! worktree_has_live_cwd "$wt"; then
      if worktree_idle "$wt"; then
        remove_worktree "$wt" "$repo"
        continue
      fi
    else
      log "skip active worktree: $wt"
      continue
    fi
    if ((can_check_branches)) && [[ -n "$branch" ]] && grep -qxF -- "$branch" <<<"$merged" &&
      [[ -z "$(git -C "$wt" status --porcelain 2>/dev/null)" ]]; then
      if git -C "$repo" worktree remove "$wt" 2>>"$LOG"; then
        log "removed merged worktree: $wt ($branch)"
        wt_count=$((wt_count + 1))
      fi
    fi
  done < <(linked_worktrees "$repo" | awk -F '\t' '{ path=$1; depth=gsub(/\//, "/", path); print depth "\t" $0 }' | sort -rn | cut -f2-)
  git -C "$repo" worktree prune 2>>"$LOG"
  prune_worktree_backups "$repo"
  ((can_check_branches)) || return 0

  checked_out=$(git -C "$repo" worktree list --porcelain | sed -n 's|^branch refs/heads/||p')
  while IFS= read -r branch; do
    [[ -n "$branch" ]] || continue
    grep -qxF -- "$branch" <<<"$checked_out" && continue
    if git -C "$repo" branch -D "$branch" >/dev/null 2>>"$LOG"; then
      log "deleted branch: $repo $branch"
      br_count=$((br_count + 1))
    fi
  done <<<"$merged"
}

# One process-table scan protects every candidate worktree in this run.
worktree_cwds=$(lsof -d cwd -Fn 2>/dev/null || true)
while IFS= read -r repo; do
  cleanup_repo "$repo"
done < <(git_repos)

# 3a) Move abandoned directories in Herdr's worktree area to the undo trash.
herdr_worktrees="$HOME/.herdr/worktrees"
while IFS= read -r dir; do
  if [[ -e "$dir/.git" ]]; then
    log "skip orphan candidate with .git: $dir"
    continue
  fi
  if worktree_has_live_cwd "$dir"; then
    log "skip active orphan directory: $dir"
    continue
  fi
  [[ -n "$(find "$dir" -mtime "-$WORKTREE_IDLE_DAYS" -print -quit 2>/dev/null)" ]] && continue
  if mv "$dir" "$TRASH/herdr-worktree-$(date +%s)-$RANDOM-$(basename "$dir")"; then
    log "trashed orphan worktree directory: $dir"
    idle_wt_count=$((idle_wt_count + 1))
  fi
done < <(find "$herdr_worktrees" -mindepth 2 -maxdepth 2 -type d 2>/dev/null)

# 3b) Claude Code projects: one directory per working directory, holding its
# sessions, their subagent runs and its auto-memory. A project is idle when
# neither it nor anything inside it was modified within the threshold (default
# 30 days); the directory's own mtime tracks only its direct entries, so the
# search descends. Runs before the session leg, so an idle project leaves
# whole. Moved to the trash, so the purge above leaves a two-day undo window.
while IFS= read -r dir; do
  [[ -n "$(find "$dir" -mtime "-$PROJECT_MAX_AGE_DAYS" -print -quit 2>/dev/null)" ]] && continue
  if mv "$dir" "$TRASH/claude-project-$(date +%s)-$RANDOM-$(basename "$dir")"; then
    log "trashed claude project: $dir"
    project_count=$((project_count + 1))
  fi
done < <(find "$CLAUDE_PROJECTS" -mindepth 1 -maxdepth 1 -type d 2>/dev/null)

# 4) Claude Code and Pi sessions: one .jsonl per session, appended on every
# turn, so mtime is the last activity and a resumed old session stays. Both
# keep subagent runs and tool output in a same-named sibling directory, which
# goes with the file. Moved to the trash, so the purge above leaves a two-day undo window
# (the rename resets ctime). Claude Code's own cleanupPeriodDays sits above this
# threshold as a backstop, so this script decides first.
trash_session() {
  local file=$1 label=$2 stamp
  stamp="$label-session-$(date +%s)-$RANDOM"
  mv "$file" "$TRASH/$stamp-$(basename "$file")" || return 1
  if [[ -d "${file%.jsonl}" ]]; then
    mv "${file%.jsonl}" "$TRASH/$stamp-$(basename "${file%.jsonl}")" ||
      log "left behind: ${file%.jsonl}"
  fi
  log "trashed $label session: $file"
}
aged_sessions() {
  find "$1" -mindepth "$2" -maxdepth "$2" -type f -name '*.jsonl' \
    -mtime "+$SESSION_MAX_AGE_DAYS" 2>/dev/null
}
while IFS= read -r file; do
  trash_session "$file" claude && claude_count=$((claude_count + 1))
done < <(aged_sessions "$CLAUDE_PROJECTS" 2)
while IFS= read -r file; do
  trash_session "$file" pi && pi_count=$((pi_count + 1))
done < <(aged_sessions "$PI_SESSIONS" 2)

# 4b) Agent run directories under ~/.claude/artifacts: one directory per tdd,
# review, or spec run, written while the run is live and read afterwards as
# evidence. A directory is idle when neither it nor anything inside it was
# modified within the threshold (default 30 days); the directory's own mtime
# tracks only its direct entries, so the search descends. Moved to the trash,
# so the purge above leaves a two-day undo window.
while IFS= read -r dir; do
  [[ -n "$(find "$dir" -mtime "-$ARTIFACT_MAX_AGE_DAYS" -print -quit 2>/dev/null)" ]] && continue
  if mv "$dir" "$TRASH/artifact-$(date +%s)-$RANDOM-$(basename "$dir")"; then
    log "trashed artifact: $dir"
    artifact_count=$((artifact_count + 1))
  fi
done < <(find "$ARTIFACTS" -mindepth 1 -maxdepth 1 -type d 2>/dev/null)

# 5) OpenCode sessions, deleted only through its CLI: direct writes to
# opencode.db are barred (#255), because event replay needs contiguous sequence
# numbers. The database is read only to find root sessions idle past the
# threshold, since `opencode session list` sees one project and at most 100
# sessions. Deleting a root also deletes its subagent sessions. Skipped while
# any process holds the database open: a live client keeps sessions in memory.
opencode_sessions() {
  [[ -f "$OPENCODE_DB" ]] || return 0
  local tool
  for tool in opencode sqlite3 lsof; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      log "skip opencode sessions: $tool not found"
      return 0
    fi
  done
  if [[ -n "$(lsof -t "$OPENCODE_DB" 2>/dev/null)" ]]; then
    log "skip opencode sessions: database in use"
    return 0
  fi

  local cutoff_ms=$((($(date +%s) - SESSION_MAX_AGE_DAYS * 86400) * 1000))
  local ids id
  if ! ids=$(sqlite3 -readonly "$OPENCODE_DB" \
    "select id from session where parent_id is null and time_updated < $cutoff_ms" 2>>"$LOG"); then
    log "skip opencode sessions: database read failed"
    return 0
  fi
  while IFS= read -r id; do
    # The id is interpolated into SQL below.
    [[ "$id" =~ ^ses_[A-Za-z0-9]+$ ]] || continue
    opencode session delete --pure "$id" >/dev/null 2>>"$LOG" || {
      log "opencode session delete failed: $id"
      continue
    }
    # Session.remove logs and swallows its own errors, so exit 0 is not proof.
    if [[ -z "$(sqlite3 -readonly "$OPENCODE_DB" "select 1 from session where id = '$id'" 2>>"$LOG")" ]]; then
      log "deleted opencode session: $id"
      oc_count=$((oc_count + 1))
    else
      log "opencode session still present after delete: $id"
    fi
  done <<<"$ids"
}
opencode_sessions

# 6) Give the pages freed in opencode.db back to the filesystem. SQLite reuses
# free pages but never releases them; VACUUM rewrites the file without them.
# Gated on free pages, not on file size: under the retention above the file
# settles at 90 days of live data, so a size gate would rewrite all of it daily
# to return one day's deletions. VACUUM needs an exclusive lock, so the leg
# skips a database in use. Free space must hold the backup (the whole file)
# and VACUUM's temporary copy (up to twice the file).
# The backup goes to the trash, so the purge above keeps it two days. `.backup`
# folds committed WAL frames into one self-contained file. Restore: quit every
# OpenCode client, delete opencode.db-wal and opencode.db-shm, then copy the
# backup over opencode.db.
file_bytes() { stat -c %s "$1" 2>/dev/null || stat -f %z "$1"; }
compact_opencode_db() {
  [[ -f "$OPENCODE_DB" ]] || return 0
  local tool
  for tool in sqlite3 lsof; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      log "skip opencode-db: $tool not found"
      return 0
    fi
  done

  # No -readonly here: a read-only connection cannot open a WAL database whose
  # -shm sidecar is gone, and Linux sqlite removes it on the last close.
  local free_bytes
  if ! free_bytes=$(sqlite3 "$OPENCODE_DB" \
    "select freelist_count * page_size from pragma_freelist_count(), pragma_page_size()" 2>>"$LOG"); then
    log "skip opencode-db: database read failed"
    return 0
  fi
  ((free_bytes >= OPENCODE_DB_RECLAIM_MB * 1048576)) || return 0
  if [[ -n "$(lsof -t "$OPENCODE_DB" 2>/dev/null)" ]]; then
    log "skip opencode-db: database in use"
    return 0
  fi

  local before after avail_kb backup
  before=$(file_bytes "$OPENCODE_DB")
  avail_kb=$(df -Pk "$(dirname "$OPENCODE_DB")" | awk 'NR == 2 { print $4 }')
  if ((avail_kb * 1024 < 3 * before)); then
    log "skip opencode-db: needs $((3 * before / 1048576)) MB free, has $((avail_kb / 1024)) MB"
    return 0
  fi
  backup="$TRASH/opencode-db-backup-$(date +%s)-$RANDOM.db"
  if ! sqlite3 "$OPENCODE_DB" ".backup '$backup'" 2>>"$LOG"; then
    log "skip opencode-db: backup failed"
    rm -f "$backup"
    return 0
  fi
  # In WAL mode the rewritten pages land in the WAL; the checkpoint moves them
  # into the file and truncates it.
  if ! sqlite3 "$OPENCODE_DB" "vacuum; pragma wal_checkpoint(truncate);" >/dev/null 2>>"$LOG"; then
    log "opencode-db vacuum failed, backup kept: $backup"
    return 0
  fi
  after=$(file_bytes "$OPENCODE_DB")
  oc_db_report="opencode-db: $((before / 1048576)) MB -> $((after / 1048576)) MB"
  log "$oc_db_report (backup: $backup)"
}
compact_opencode_db

# 7) Docker keeps its own age and in-use rules. Resolve one local endpoint
# once, then pass it explicitly so context changes cannot split the stage.
docker_cache_report=""
docker_image_report=""
docker_network_report=""
docker_success_count=0
docker_deleted=0
docker_endpoint=""
docker_cli=""
docker_cleanup() {
  local configured_host configured_context context endpoint output space count
  configured_host=${DOCKER_HOST:-}
  configured_context=${DOCKER_CONTEXT:-}

  docker_cli=$(command -v docker 2>/dev/null || true)
  if [[ -z "$docker_cli" ]]; then
    log "skip docker cleanup: Docker CLI not found"
    return 0
  fi

  if [[ -n "$configured_host" ]]; then
    endpoint=$configured_host
  else
    if [[ -n "$configured_context" ]]; then
      context=$configured_context
    else
      context=$("$docker_cli" context show 2>>"$LOG") || {
        log "skip docker cleanup: cannot determine current context"
        return 0
      }
    fi
    endpoint=$(
      "$docker_cli" context inspect "$context" \
        --format '{{.Endpoints.docker.Host}}' 2>>"$LOG"
    ) || {
      log "skip docker cleanup: cannot inspect context: $context"
      return 0
    }
  fi

  if [[ "$endpoint" != unix://* ]]; then
    log "skip docker cleanup: non-Unix endpoint: $endpoint"
    return 0
  fi
  docker_endpoint=$endpoint

  # Probe the frozen daemon before prune. Some Docker clients fail while
  # initializing prune against an unavailable Unix socket without reporting a
  # connection error, but `info` reports the unavailable daemon without changing it.
  if ! output=$(DOCKER_CONTEXT='' DOCKER_HOST='' BUILDX_BUILDER='' \
    "$docker_cli" --host "$docker_endpoint" info --format '{{.ServerVersion}}' 2>&1); then
    log "skip docker cleanup: Docker daemon unavailable: $output"
    return 0
  fi

  docker_prune_failure() {
    local label=$1 output=$2
    case "$output" in
      *[Cc]onnect*)
        log "docker cleanup unavailable (cannot connect to Docker daemon) during $label prune: $output"
        ;;
      *)
        log "docker $label prune failed: $output"
        ;;
    esac
  }

  docker_prune() {
    local resource=$1 label=$2 output space count
    case "$resource" in
      builder)
        if output=$(DOCKER_CONTEXT='' DOCKER_HOST='' BUILDX_BUILDER=default \
          "$docker_cli" --host "$docker_endpoint" builder prune \
          --all --force --filter until=336h 2>&1); then
          space=$(docker_reclaimed_space "$output")
          docker_cache_report=$space
          docker_success_count=$((docker_success_count + 1))
          docker_deleted_cache "$output" && docker_deleted=1
          log "docker cache: $space"
        else
          docker_prune_failure cache "$output"
        fi
        ;;
      image)
        if output=$(DOCKER_CONTEXT='' DOCKER_HOST='' BUILDX_BUILDER='' \
          "$docker_cli" --host "$docker_endpoint" image prune \
          --all --force --filter until=336h 2>&1); then
          space=$(docker_reclaimed_space "$output")
          docker_image_report=$space
          docker_success_count=$((docker_success_count + 1))
          docker_has_deletion_listing "$output" 'Deleted Images:' && docker_deleted=1
          log "docker images: $space"
        else
          docker_prune_failure images "$output"
        fi
        ;;
      network)
        if output=$(DOCKER_CONTEXT='' DOCKER_HOST='' BUILDX_BUILDER='' \
          "$docker_cli" --host "$docker_endpoint" network prune \
          --force --filter until=336h 2>&1); then
          count=$(docker_deleted_networks "$output")
          docker_network_report=$count
          docker_success_count=$((docker_success_count + 1))
          ((count > 0)) && docker_deleted=1
          log "docker networks: $count"
        else
          docker_prune_failure networks "$output"
        fi
        ;;
    esac
  }

  docker_reclaimed_space() {
    local value
    value=$(printf '%s\n' "$1" | awk '
      /^Total reclaimed space:[[:space:]]*/ {
        sub(/^Total reclaimed space:[[:space:]]*/, "")
        value = $0
      }
      /^Total:[[:space:]]*/ {
        sub(/^Total:[[:space:]]*/, "")
        value = $0
      }
      END { print value }
    ')
    [[ -n "$value" ]] && printf '%s\n' "$value" || printf '0B\n'
  }

  docker_has_deletion_listing() {
    local output=$1 header=$2
    awk -v header="$header" '
      $0 == header { listing = 1; next }
      listing && NF { deleted = 1; exit }
      END { exit deleted ? 0 : 1 }
    ' <<<"$output"
  }

  docker_deleted_cache() {
    awk '
      /^Deleted build cache objects:$/ { legacy_listing = 1; next }
      legacy_listing && NF { deleted = 1; exit }
      /^ID([[:space:]]|$)/ && /RECLAIMABLE/ && /SIZE/ { buildx_table = 1; next }
      buildx_table && /^Total:[[:space:]]*/ { exit }
      buildx_table && NF { deleted = 1; exit }
      END { exit deleted ? 0 : 1 }
    ' <<<"$1"
  }

  docker_deleted_networks() {
    awk '
      /^Deleted Networks:$/ { listing=1; next }
      listing && NF == 0 { exit }
      listing { count++ }
      END { print count + 0 }
    ' <<<"$1"
  }

  # `docker builder prune` delegates to Buildx. Pin the default builder while
  # the explicit host keeps this command on the resolved daemon.
  docker_prune builder cache
  docker_prune image images
  docker_prune network networks
}
docker_cleanup

echo "$today" >"$STAMP"
summary="omc: $omc_count, worktrees: $wt_count, branches: $br_count, trash: $trash_count, claude projects: $project_count, claude sessions: $claude_count, pi sessions: $pi_count, opencode sessions: $oc_count, artifacts: $artifact_count"
((idle_wt_count > 0)) && summary+=", idle worktrees: $idle_wt_count"
((backup_pruned_count > 0)) && summary+=", worktree backups pruned: $backup_pruned_count"
[[ -n "$oc_db_report" ]] && summary+=", $oc_db_report"
if ((docker_success_count > 0)); then
  summary+=", Docker cache: ${docker_cache_report:-error}, Docker images: ${docker_image_report:-error}, Docker networks: ${docker_network_report:-error}"
fi
log "done — $summary"

if [[ ( $((omc_count + wt_count + idle_wt_count + br_count + trash_count + project_count + claude_count + pi_count + oc_count + artifact_count + backup_pruned_count)) -gt 0 || -n "$oc_db_report" || "$docker_deleted" == 1 ) &&
  -z "${MORNING_CLEANUP_NO_NOTIFY:-}" ]] &&
  command -v osascript >/dev/null 2>&1; then
  osascript -e "display notification \"$summary\" with title \"Morning cleanup\"" 2>>"$LOG" || true
fi
