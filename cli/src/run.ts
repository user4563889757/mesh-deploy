import { execFile } from "node:child_process";
import { promisify } from "node:util";

const exec = promisify(execFile);

export interface RunOptions {
  cwd?: string;
  env?: NodeJS.ProcessEnv;
  timeoutMs?: number;
}

export interface RunResult {
  stdout: string;
  stderr: string;
}

export class MissingBinaryError extends Error {
  constructor(public readonly bin: string, public readonly hint: string) {
    super(`\`${bin}\` not found on PATH. ${hint}`);
    this.name = "MissingBinaryError";
  }
}

/** Run a command, returning trimmed output; turns ENOENT into a clear error. */
export async function run(bin: string, args: string[], opts: RunOptions = {}): Promise<RunResult> {
  try {
    const { stdout, stderr } = await exec(bin, args, {
      cwd: opts.cwd,
      env: opts.env ?? baseEnv(),
      timeout: opts.timeoutMs ?? 120_000,
      maxBuffer: 32 * 1024 * 1024,
    });
    return { stdout: stdout.trim(), stderr: stderr.trim() };
  } catch (err) {
    const e = err as NodeJS.ErrnoException & { stderr?: string; stdout?: string };
    if (e.code === "ENOENT") throw new MissingBinaryError(bin, hintFor(bin));
    const detail = (e.stderr || e.stdout || e.message || "").trim();
    throw new Error(`${bin} failed: ${detail}`);
  }
}

export async function which(bin: string): Promise<boolean> {
  try {
    // I1: `bin` is passed as a positional argument, never interpolated into the
    // shell string. The script itself is a fixed literal.
    await exec("sh", ["-c", 'command -v "$1" >/dev/null 2>&1', "sh", bin]);
    return true;
  } catch {
    return false;
  }
}

function baseEnv(): NodeJS.ProcessEnv {
  // I6: pass only what a build needs; never the whole environment.
  const keep = ["PATH", "HOME", "TMPDIR", "TMP", "TEMP", "LANG", "LC_ALL", "TZ", "SHELL"];
  const env: NodeJS.ProcessEnv = {};
  for (const name of keep) {
    const value = process.env[name];
    if (value !== undefined) env[name] = value;
  }
  return env;
}

function hintFor(bin: string): string {
  if (bin === "ipfs-cluster-ctl") return "Install IPFS Cluster, or run a node with install.sh.";
  if (bin === "ipfs") return "Install kubo (the IPFS daemon), or run a node with install.sh.";
  if (bin === "shox") return "Handshake publishing needs the shoX tool (see docs).";
  return "Install it and retry.";
}
