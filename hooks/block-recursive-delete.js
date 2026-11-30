// PreToolUse hook (Bash, PowerShell): blocks recursive deletes.
// Background: 28.11.2026 `git worktree remove --force` followed a junction and deleted C:\Scripts\Node\cp-tool.
// The only allowed path is C:\Scripts\shipyard\scripts\Remove-ShipyardWorktree.ps1.
// Exit 2 = block; the stderr message goes back to the model.
let raw = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", (c) => (raw += c));
process.stdin.on("end", () => {
  let cmd = "";
  try {
    const input = JSON.parse(raw || "{}");
    cmd = String((input.tool_input && input.tool_input.command) || "");
  } catch (e) {
    process.exit(0);
  }
  if (!cmd) process.exit(0);
  if (/Remove-ShipyardWorktree\.ps1/i.test(cmd)) process.exit(0);
  if (/Remove-FolderSafe\.ps1/i.test(cmd)) process.exit(0);

  const rules = [
    [/\bgit\b[^\n|;&]*\bworktree\s+remove\b/i, "git worktree remove"],
    [/(?<!\bgit\s+)\b(remove-item|ri|rm|del|erase|rmdir|rd)\b[^\n|;&]*\s-r(e(c(u(r(s(e)?)?)?)?)?)?(\s|$|:)/i, "Remove-Item -Recurse"],
    [/(?<!\bgit\s+)\brm\s+(-[a-z]*r[a-z]*\b|--recursive\b)/i, "rm -r"],
    [/\b(rd|rmdir)(\s+\/[a-z])*\s+\/s\b/i, "rd /s"],
    [/\b(rd|rmdir)\b[^\n|;&]*\s\/s\b/i, "rd /s"],
    [/Directory\]::Delete\([^)]*\$true/i, "[IO.Directory]::Delete(..., $true)"],
    [/\brmtree\b/i, "shutil.rmtree"],
    [/\brm(Sync)?\s*\([^)]*recursive\s*:\s*true/i, "fs.rm recursive"],
  ];
  for (const [re, name] of rules) {
    if (re.test(cmd)) {
      process.stderr.write(
        `BLOCKED (${name}): recursive deletes are not allowed (incident 28.11, cp-tool deleted through a junction).\n` +
          `1) List the junctions: Get-ChildItem <folder> -Recurse -Force -Attributes ReparsePoint\n` +
          `2) Remove each junction itself: cmd /c rmdir <link> (without /s)\n` +
          `3) Remove a worktree/folder only with C:\\Scripts\\shipyard\\scripts\\Remove-ShipyardWorktree.ps1\n` +
          `Anything else: ask ML to run it himself.\n`
      );
      process.exit(2);
    }
  }
  process.exit(0);
});
