Cosmos 0.0.113: Git commit hygiene

UpdateAndRun.bat commit now invokes the new commit preparation script before the existing GitHub commit/push workflow.
The preparation normalizes .bat/.cmd whitespace and CRLF, preserves UTF-8 BOM where present, and unstages only newly-added patcher backup files.
An idempotent helper adds *.bak and *.bak.* patterns to existing .gitignore without clobbering it.
A .gitattributes file declares CRLF launchers and LF C/C#/PowerShell source.
The existing GitHub commit script remains responsible for branch/remote safety checks, staging, diff --cached --check, commit and non-force push.
UpdateAndRun.bat with no parameter retains its update/build/test/run behavior; run still launches the existing ISO.
