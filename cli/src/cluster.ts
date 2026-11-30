import { readdir, readFile, stat } from "node:fs/promises";
import { basename, join } from "node:path";
import type { Config } from "./config.js";

export interface Pinned {
  cid: string;
  method: "cluster" | "kubo";
}

/** Every regular file under `root`, as paths relative to `root`. */
async function walk(root: string, prefix = ""): Promise<string[]> {
  const entries = await readdir(join(root, prefix), { withFileTypes: true });
  const files: string[] = [];
  for (const entry of entries) {
    const rel = prefix ? `${prefix}/${entry.name}` : entry.name;
    if (entry.isDirectory()) files.push(...(await walk(root, rel)));
    else if (entry.isFile()) files.push(rel);
    else if (entry.isSymbolicLink()) {
      // Follow links to files; skip linked directories so a loop cannot hang.
      const target = await stat(join(root, rel)).catch(() => null);
      if (target?.isFile()) files.push(rel);
    }
  }
  return files;
}

/** Build a multipart body where each part is named "<site>/<relative path>". */
async function formFor(dir: string): Promise<FormData> {
  const base = basename(dir);
  const form = new FormData();
  for (const rel of await walk(dir)) {
    const bytes = await readFile(join(dir, rel));
    form.append("file", new Blob([bytes]), `${base}/${rel}`);
  }
  return form;
}

function lastCid(text: string): string | null {
  let cid: string | null = null;
  for (const line of text.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed.startsWith("{")) continue;
    try {
      const row = JSON.parse(trimmed) as { cid?: string; Hash?: string };
      const value = row.cid ?? row.Hash;
      if (value) cid = value;
    } catch {
      /* ignore partial lines */
    }
  }
  return cid;
}

function authHeader(cfg: Config): Record<string, string> {
  if (!cfg.clusterUser || !cfg.clusterPassword) return {};
  const token = Buffer.from(`${cfg.clusterUser}:${cfg.clusterPassword}`).toString("base64");
  return { authorization: `Basic ${token}` };
}

async function post(url: string, form: FormData, headers: Record<string, string>): Promise<string> {
  const res = await fetch(url, {
    method: "POST",
    body: form,
    headers,
    signal: AbortSignal.timeout(600_000),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${res.status} ${text.slice(0, 200)}`);
  return text;
}

/** Add + pin through the cluster REST API (no external binaries needed). */
async function addToCluster(cfg: Config, dir: string, log: (m: string) => void): Promise<Pinned> {
  log(`pinning via cluster ${cfg.cluster}`);
  const url = `${cfg.cluster.replace(/\/+$/, "")}/add?recursive=true&quieter=true&name=ouro`;
  const cid = lastCid(await post(url, await formFor(dir), authHeader(cfg)));
  if (!cid) throw new Error("cluster add returned no CID");
  return { cid, method: "cluster" };
}

/** Fallback: add + pin on a local kubo daemon. */
async function addToKubo(cfg: Config, dir: string, log: (m: string) => void): Promise<Pinned> {
  log(`adding via kubo ${cfg.ipfs}`);
  const url = `${cfg.ipfs.replace(/\/+$/, "")}/api/v0/add?recursive=true&pin=true&quieter=true`;
  const cid = lastCid(await post(url, await formFor(dir), {}));
  if (!cid) throw new Error("ipfs add returned no CID");
  return { cid, method: "kubo" };
}

/**
 * Add the built site and pin it. The cluster REST API is preferred so content
 * is replicated; a local kubo daemon is the fallback when no cluster answers.
 */
export async function addAndPin(cfg: Config, dir: string, log: (m: string) => void): Promise<Pinned> {
  try {
    return await addToCluster(cfg, dir, log);
  } catch (err) {
    log(`cluster unavailable (${(err as Error).message.split("\n")[0]}); trying kubo`);
  }
  return addToKubo(cfg, dir, log);
}
