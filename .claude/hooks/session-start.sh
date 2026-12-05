#!/usr/bin/env bash
# Runs when a Claude session starts in this project (SessionStart hook).
# Prints what other sessions are working on, so this one doesn't collide
# with them. Everything printed here is added to the session's context.
# Read-only: it fetches, but never changes branches or files.

# Work from the checkout this script lives in, wherever the hook is run from.
cd "$(dirname "$0")/../.." || exit 0
cd "$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0

git fetch --quiet --prune origin 2>/dev/null

echo "## Other work in progress (from .claude/hooks/session-start.sh)"
echo
echo "You are on branch: $(git branch --show-current)"
behind=$(git rev-list --count HEAD..origin/main 2>/dev/null)
if [ -n "$behind" ] && [ "$behind" -gt 0 ]; then
	echo "origin/main has $behind commit(s) you don't have. Start new work from origin/main."
fi
echo

echo "### Claimed tasks: branches on GitHub not merged into main"
claimed=$(git for-each-ref --sort=-committerdate refs/remotes/origin \
	--format='%(refname:short)|%(committerdate:relative)|%(subject)' |
	grep -v -e '^origin/main|' -e '^origin/HEAD|' -e '^origin|' |
	while IFS='|' read -r ref when subject; do
		if [ "$(git rev-list --count "origin/main..$ref")" -gt 0 ]; then
			echo "- ${ref#origin/} (last commit $when): $subject"
		fi
	done)
echo "${claimed:-- none}"
echo

if command -v gh >/dev/null 2>&1; then
	echo "### Open pull requests"
	prs=$(gh pr list --state open --limit 20 \
		--json number,title,headRefName,isDraft \
		--template '{{range .}}- #{{.number}} {{if .isDraft}}[draft] {{end}}{{.title}} ({{.headRefName}}){{"\n"}}{{end}}' 2>/dev/null)
	echo "${prs:-- none}"
	echo
fi

echo "### Other folders (worktrees) on this computer"
git worktree list --porcelain | awk '/^worktree /{sub(/^worktree /,""); print}' |
	while read -r dir; do
		[ "$dir" = "$(pwd -W 2>/dev/null || pwd)" ] && continue
		[ "$dir" = "$(pwd)" ] && continue
		branch=$(git -C "$dir" branch --show-current 2>/dev/null)
		changed=$(git -C "$dir" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
		echo "- $dir on ${branch:-detached}, $changed uncommitted file(s)"
	done
echo

echo "Before editing the map (boss-rush.rbxl), default.project.json or"
echo "src/shared/Config.luau, check with any session working on them (see CLAUDE.md)."
exit 0
