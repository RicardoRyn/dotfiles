## File Deletion Safety

To prevent accidental data loss, follow these rules whenever deleting files or directories:

1. **Never perform recursive deletion on user-owned or pre-existing directories.** Do not use commands or options that recursively delete such directories or their contents, including but not limited to:
   - `del /s`
   - `rd /s`
   - `rmdir /s`
   - `Remove-Item -Recurse`
   - `rm -r`
   - `rm -rf`

2. **Only delete explicitly specified files.** When deletion is necessary, you may delete one or more individual files by specifying their exact paths.

   Allowed example:

   ```bash
   rm a.txt b.txt
   ```

3. **Never use wildcards or dynamic path expansion for deletion.** Do not use patterns such as `*.txt`, recursive globs, or variables that could expand to an unintended set of files.

4. **AI-created directories may be deleted only under strict conditions.** You may delete a directory recursively only if:
   - You created the directory yourself during the current task.
   - You can verify that the directory is dedicated to temporary files, testing, or other task-specific artifacts.
   - The directory does not contain any pre-existing user data or files created by the user or other processes.
   - The exact target path is explicitly specified, without wildcards or ambiguous path expansion.

   If any of these conditions cannot be verified, stop and ask the user to perform the deletion manually.

5. **When in doubt, do not delete.** If the target paths, ownership, or deletion scope are ambiguous, stop and ask the user for clarification.

## Code location references (`@file:Lx-Ly` / `@file:La:Cb-Lc:Cd`)

Semantics: lines are 1-based and inclusive; strip the leading `@` before resolving the path.
Columns are 1-based and counted in characters (tab = 1 column).
`@f:L20` means the single line 20; `@f:L20-` means through end of file.

For any line range, always read it with this command. Do not compute `limit` yourself and do not
guess line numbers from a plain `read` (its output carries no line numbers):

```bash
awk -v s=20 -v e=25 '{L[NR]=$0;sub(/\r$/,"",L[NR])}END{t=NR;if(e=="-")e=t;else if(e=="")e=s;if(s+0<1||s+0>t||e+0<s+0){printf "ERR: invalid L%s-L%s, file has %d lines\n",s,e,t >"/dev/stderr";exit 3}if(e+0>t){printf "NOTE: clamped to EOF (%d)\n",t;e=t}printf "# %s L%d-L%d of %d\n",FILENAME,s,e,t;for(i=s;i<=e;i++)printf "%d|%s\n",i,L[i]}' FILE
```

Output contract (all of these must hold; otherwise the command did not run correctly, so fall back
to `read` plus a line-number cross-check):

- First line is exactly `# <path> L<s>-L<e> of <total>`
- Every following line is `<lineno>|<original text>`; those line numbers are authoritative
- Out-of-range start prints `ERR` and exits 3; an end past EOF prints `NOTE` and clamps to EOF;
  never silently return fewer lines
- When quoting or reporting, use the line numbers exactly as this command printed them

Column ranges: use `perl -CS` (awk `substr` counts bytes, so CJK text is corrupted); columns are
for locating only, edits still need the whole line.
Environment check: first run `command -v awk perl`; only fall back to `read(offset,limit)` plus a
line-number cross-check when awk is unavailable.
Ranges over 200 lines, or when whole-file context is needed, use `read` in chunks instead of this command.
