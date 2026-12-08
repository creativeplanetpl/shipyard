const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const readline = require("node:readline");

const defaultRoot = path.join(process.env.CODEX_HOME || path.join(os.homedir(), ".codex"), "sessions");

async function latestRollout(root) {
  let latest = null;
  async function walk(directory) {
    for (const entry of await fs.promises.readdir(directory, { withFileTypes: true })) {
      const file = path.join(directory, entry.name);
      // Do not follow links outside the sessions directory.
      if (entry.isDirectory()) await walk(file);
      else if (entry.isFile() && /^rollout-.*\.jsonl$/.test(entry.name)) {
        const stat = await fs.promises.stat(file);
        if (!latest || stat.mtimeMs > latest.mtimeMs) latest = { file, mtimeMs: stat.mtimeMs };
      }
    }
  }
  await walk(root);
  return latest;
}

function timestamp(value, epoch = false) {
  if (value == null || value === "" || typeof value === "boolean") return null;
  if (epoch) {
    const number = Number(value);
    if (!Number.isFinite(number) || number <= 0) return null;
    value = number < 1e12 ? number * 1000 : number;
  }
  const date = new Date(value);
  return Number.isFinite(date.getTime()) ? date.toISOString() : null;
}

function unavailable(note) {
  return { state: "unavailable", source: "Codex local session log", windows: [], note };
}

// `refusal` is a block Codex reported outside the "codex" limit (another pool such as "premium",
// or a turn that ended with usage_limit_exceeded). It holds until a window of that run resets.
function normalize(limits, observedAt, now = new Date(), refusal = "") {
  let renewed = false;
  const windows = [limits.primary, limits.secondary].flatMap((block) => {
    if (!block || typeof block.used_percent !== "number" || !Number.isFinite(block.used_percent)) return [];
    const minutes = block.window_minutes;
    const label = minutes === 300 ? "5 hours" : minutes === 10080 ? "7 days"
      : typeof minutes === "number" && minutes > 0 ? `${minutes} minutes` : "Usage window";
    const resetsAt = timestamp(block.resets_at, true);
    // A window whose reset time has passed renewed after the last Codex run: show it empty, not full.
    if (resetsAt && Date.parse(resetsAt) <= now.getTime()) {
      renewed = true;
      return [{ label, used: 0, resetsAt: null }];
    }
    return [{ label, used: Math.max(0, Math.min(100, block.used_percent)), resetsAt }];
  });
  const own = typeof limits.rate_limit_reached_type === "string" ? limits.rate_limit_reached_type : "";
  // Codex lifted earlier blocks once a window renewed (seen 2026-12-08), so a renewed window clears them.
  const reason = renewed && windows.length ? "" : (own || refusal).slice(0, 120);
  if (!windows.length && !reason) return unavailable("The latest Codex rate-limit event contains no usable windows.");
  if (reason && windows.length && windows.every((window) => window.used < 100)) {
    // Codex refused work below 100% (e.g. at 98%): show the fullest window as exhausted so /pace,
    // /model and the tray do not offer Codex until it resets.
    const fullest = windows.reduce((a, b) => (b.used > a.used ? b : a));
    fullest.used = 100;
  }
  const blocked = Boolean(reason) || windows.some((window) => window.used >= 100);
  const note = [
    "Last Codex run; not a live check. Codex limits are separate from ChatGPT chat limits.",
    reason === "workspace_owner_credits_depleted"
      ? "Codex refused work: workspace credits depleted. Shown as exhausted until a window resets; a reset may not restore access."
      : reason === "usage_limit_exceeded" ? "Codex refused work: usage limit reached. Shown as exhausted until a window resets."
      : reason ? `Reported block: ${reason}.` : blocked ? "A usage window was exhausted in this snapshot." : "",
    renewed ? "A window has reset since that run and is shown as 0%." : "",
    limits.credits?.has_credits === false && !limits.credits?.unlimited
      ? "No extra credits reported (this alone does not mean the included quota is blocked)." : "",
  ].filter(Boolean).join(" ");
  return { state: blocked ? "blocked" : "snapshot", source: "Codex local session log",
    observedAt: timestamp(observedAt), windows, note };
}

async function readLatestUsage(root = defaultRoot, now = new Date()) {
  let latest;
  try { latest = await latestRollout(root); }
  catch (error) {
    if (error.code === "ENOENT") return unavailable("No Codex sessions found. Run Codex locally to create a usage log.");
    throw error;
  }
  if (!latest) return unavailable("No Codex rollout logs found. Run Codex locally first.");
  let limits = null;
  let observedAt = null;
  let refusal = null;
  const stream = fs.createReadStream(latest.file, { encoding: "utf8" });
  const lines = readline.createInterface({ input: stream, crlfDelay: Infinity });
  try {
    for await (const line of lines) {
      // Parse JSON, not regex brace fragments; never return conversation content.
      if (!line.includes('"rate_limits"') && !line.includes("usage_limit_exceeded")) continue;
      let entry;
      try { entry = JSON.parse(line); } catch { continue; } // A writer may have an incomplete final line.
      const payload = entry.payload;
      if (entry.type !== "event_msg" || !payload) continue;
      if (payload.type === "task_complete" && payload.error?.codex_error_info === "usage_limit_exceeded") {
        refusal = refusal || "usage_limit_exceeded";
        continue;
      }
      const block = payload.rate_limits;
      if (payload.type !== "token_count" || !block || typeof block !== "object") continue;
      const reached = typeof block.rate_limit_reached_type === "string" ? block.rate_limit_reached_type : "";
      if (block.limit_id && block.limit_id !== "codex") {
        // Another pool (e.g. "premium") carries only the block, not percentages: keep the block.
        if (reached) refusal = reached;
        continue;
      }
      limits = block;
      observedAt = entry.timestamp;
      refusal = null; // A later "codex" reading means Codex worked again after any earlier block.
    }
  } finally { lines.close(); stream.destroy(); }
  if (limits || refusal) return normalize(limits || {}, observedAt, now, refusal || "");
  return unavailable("The newest Codex session has no rate-limit data yet. Older sessions are not used because they may belong to another account.");
}

module.exports = { readLatestUsage };