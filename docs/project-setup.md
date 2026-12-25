# Set up search in a project

Open a terminal in your Git project root. Use a short lowercase name for its QMD collection. Run search and indexing tools only against projects and session logs you are allowed to read.

| Tool | Set up and check | Refresh | Leave files out | Remove |
| --- | --- | --- | --- | --- |
| CodeGraph | `codegraph init --local-only -y`, then `codegraph status`. Expect a file and symbol count. | The MCP server watches files while OMP is active. Run `codegraph index` for a full rebuild. | `.gitignore` or `exclude` in the project root's `codegraph.json`. | `codegraph uninit`. This deletes the local index. |
| QMD | Add the folder and a context, then run `qmd update`. `qmd collection list` should show its document count. `qmd search` works immediately; run `qmd embed` for semantic search. | `qmd update`, then `qmd embed -c my-project`. | Narrow `--mask` to `docs/**/*.md`, or add `ignore:` under the collection in `~/.config/qmd/index.yml`. | `qmd collection remove my-project`. Sources stay intact. |
| Semble | `semble search "start a new agent session" . --top-k 5`. The first search builds an index; expect file paths and line numbers. | Search again; Semble refreshes changed files. | `.sembleignore`. | `semble clear index` clears its indexes; see `semble clear --help` for narrower options. |
| ast-grep | `ast-grep run --lang typescript --pattern 'console.log($A)' .`. Expect matching code locations if present. No index. | Search again. | `.gitignore`; also restrict the path argument. | No per-project state to remove. |
| CASS | No project setup. Run `cass index`, then `cass search "paseo" --mode lexical --no-maintenance --robot --limit 3`. Expect matching sessions if available. | `cass index`. | `cass sources agents exclude antigravity --keep-indexed-data`. This does not delete already indexed data. | See [CASS's docs](https://github.com/Dicklesworthstone/coding_agent_session_search). |

## Copy-paste setup

From a new project root, replace `my-project` with your collection name. The commands work in Bash and PowerShell.

```text
codegraph init --local-only -y
codegraph status
qmd collection add . --name my-project --mask '**/*.md'
qmd context add qmd://my-project 'Documentation for this project'
qmd update
qmd search 'setup' -c my-project -n 3
```

CodeGraph prints index counts. QMD lists indexed Markdown paths if `setup` appears. If the collection already exists, skip `collection add`. In Locket, the full-project mask also found generated Markdown in `sandbox/`; use a narrower mask or an `ignore:` rule if you don't want those results. If you need semantic QMD search and have enough disk headroom, run `qmd embed -c my-project`, then `qmd query 'how do I set this up?' -c my-project`. First use downloads models; CPU-only embedding and reranking can be slow. Lexical search needs neither.

### QMD on CPU-only machines

Start with `qmd search 'plugins' -c paseo`. The default `qmd query` spent about 150 seconds on query expansion alone on the Windows setup machine. If you already have embeddings, a structured query skips expansion, and `--no-rerank` skips the reranking model:

```powershell
qmd query "lex: plugins`nvec: how do plugins work" --no-rerank -c paseo -n 3
```

On Bash, use `$'lex: plugins\nvec: how do plugins work'` for the query argument. To build embeddings in bounded runs, use `qmd embed -c my-project --max-docs-per-batch 8 --timeout 20`. A timed run can save partial progress; `qmd status` shows how many documents still need embeddings. Monitor free space on `C:` even if the index is on `D:`.

## Which tool?

| Question | Tool |
| --- | --- |
| What calls `applyConfig`, and what changes if I edit it? | CodeGraph |
| Where is a new agent session started? I don't know the symbol. | Semble |
| Which TypeScript files call `console.log` with one argument? | ast-grep |
| Where are Paseo plugin installation steps documented? | QMD |
| What did I try in an earlier agent session about Paseo plugins? | CASS |

In a new OMP chat rooted in this project, ask it to use CodeGraph for a known symbol, then ask it to use `qmd search` for a heading from the docs. Check the tool calls, not just the answer. OMP may prefix the CodeGraph tool name with `mcp__`. Use plain grep for an exact string.
