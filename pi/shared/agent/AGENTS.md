## File Deletion Safety

Prevent accidental data loss.

1. Never recursively delete a user-owned or pre-existing directory. Banned: `rm -r`, `rm -rf`, `rmdir -p`, `find -delete`, `git clean -fdx`, `xargs rm`, `del /s`, `rd /s`, `Remove-Item -Recurse`.
2. Delete single files only by exact path, e.g. `rm a.txt b.txt`. No wildcards, globs, or paths expanded from shell variables.
3. A directory you created in this task may be deleted recursively only if it holds nothing but task-specific artifacts, contains nothing pre-existing or user-created, and its absolute path is written out in full.
4. Prefer moving something to a temp directory over deleting it. For VCS-level undo, use the repo's own tool: `jj undo` or `jj op restore` when `jj root` succeeds, `git stash` only in a pure-git repo. Never run mutating `git` commands inside a jj repo — jj leaves Git on a detached HEAD, and interleaving the two risks divergent change ids.
5. When in doubt, do not delete. Stop and ask about ambiguous paths, ownership, or scope.

## Code location references

`@file:L20` is a single line; `@file:L20-L25` and `@file:La:Cb-Lc:Cd` are 1-based and inclusive; `@file:L20-` runs to EOF. Columns count Unicode code points, not bytes (tab = 1). Strip the `@` before resolving the path.

Use `lnr` to read the exact range the user specified. If truncated, continue from the next unread line until the range is complete or EOF is reached. Report any missing content. Never guess line numbers.
