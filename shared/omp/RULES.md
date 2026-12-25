<!-- agent-dotfiles:start -->
## Which search tool to use

- How code works, who calls it, or what a change affects: `codegraph_explore`, only when the repo root has a `.codegraph/` folder. In a shell: `codegraph explore "<question>"`.
- Code you can describe but not name, or a repo without `.codegraph/`: `semble search "<description>" <path>`.
- Code by its shape, such as every call to `foo($A)`: the `ast_grep` tool.
- An exact string: grep.
- Markdown notes and docs: `qmd search "<words>" -c <project>`. If the wording is unknown, use `qmd query`, which is slower.
- Past Codex or Claude Code sessions: `cass search "<words>" --mode lexical --no-maintenance --robot --limit 5 --timeout 5000`. Never run `cass` alone; it opens a full-screen app.
- Do not run `codegraph init`, `qmd embed` or `cass index` unless asked.
- Text marked `[caveman: ...]` was shortened. If you need the full text, call `mcp__caveman__caveman_retrieve` with its `ccr_` handle.
<!-- agent-dotfiles:end -->
