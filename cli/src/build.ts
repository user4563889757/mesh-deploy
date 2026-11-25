import { stat } from "node:fs/promises";
import { join } from "node:path";
import { run } from "./run.js";
import type { Config } from "./config.js";

export interface BuiltSite {
  dir: string;
  built: boolean;
}

/**
 * Run the configured build command (if any) and return the directory to publish.
 * Falls back to the site directory when there is no build step.
 */
export async function buildSite(cfg: Config, log: (msg: string) => void): Promise<BuiltSite> {
  if (cfg.build) {
    log(`build: ${cfg.build}`);
    await run("sh", ["-c", cfg.build], { cwd: cfg.site });
  }

  const dir = cfg.output ? join(cfg.site, cfg.output) : cfg.site;
  const info = await stat(dir).catch(() => null);
  if (!info || !info.isDirectory()) {
    throw new Error(`output directory not found: ${dir}`);
  }
  return { dir, built: Boolean(cfg.build) };
}
