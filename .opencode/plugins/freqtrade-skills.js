// OpenCode plugin: registers skills/, turns commands/*.md into /ft-* commands and runs hooks/guard.sh before tools.
import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const GUARDED = new Set(["bash", "write", "edit", "multiedit", "patch", "apply_patch"]);

function commands() {
  const dir = path.join(root, "commands");
  return Object.fromEntries(fs.readdirSync(dir).filter((f) => f.endsWith(".md")).map((f) => {
    const [, meta, body] = fs.readFileSync(path.join(dir, f), "utf8").split(/^---\r?$/m);
    return [f.slice(0, -3), { description: JSON.parse(meta.match(/^description: (".*")/m)[1]), template: body.trim() }];
  }));
}

export const FreqtradeSkills = async () => ({
  config: async (config) => {
    config.skills = { ...config.skills, paths: [...(config.skills?.paths ?? []), path.join(root, "skills")] };
    config.command = { ...commands(), ...config.command };
  },
  "tool.execute.before": async ({ tool }, { args }) => {
    if (!GUARDED.has(tool)) return;
    const run = spawnSync("bash", ["hooks/guard.sh"], {
      cwd: root, input: JSON.stringify({ tool_name: tool, tool_input: args }), encoding: "utf8", windowsHide: true,
    });
    // Throwing stops the tool call. A guard that cannot run (no bash) stops it too.
    if (run.status !== 0) throw new Error(run.stderr || `freqtrade-skills: safety hook could not run: ${run.error ?? run.status}`);
  },
});
