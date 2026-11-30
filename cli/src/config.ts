import { readFile } from "node:fs/promises";
import { resolve } from "node:path";

export type NamingType = "hns" | "ens";

export interface Naming {
  type: NamingType;
  domain: string;
}

export interface Config {
  site: string;
  build: string | null;
  output: string;
  cluster: string;
  ipfs: string;
  gateway: string;
  key: string;
  naming: Naming | null;
  /** Optional basic-auth for the cluster REST API. */
  clusterUser?: string | undefined;
  clusterPassword?: string | undefined;
}

export const CONFIG_FILE = "mesh.config.json";

const DEFAULTS = {
  cluster: "http://127.0.0.1:9094",
  ipfs: "http://127.0.0.1:5001",
  key: "self",
};

export async function loadConfig(cwd: string, explicit?: string): Promise<Config> {
  const path = explicit ? resolve(cwd, explicit) : resolve(cwd, CONFIG_FILE);
  let raw: Record<string, unknown>;
  try {
    raw = JSON.parse(await readFile(path, "utf8")) as Record<string, unknown>;
  } catch (err) {
    if (explicit) throw new Error(`cannot read ${path}: ${(err as Error).message}`);
    raw = {};
  }

  const site = typeof raw.site === "string" && raw.site ? raw.site : ".";
  const naming = parseNaming(raw.naming);

  return {
    site: resolve(cwd, site),
    build: typeof raw.build === "string" && raw.build ? raw.build : null,
    output: typeof raw.output === "string" && raw.output ? raw.output : "",
    cluster: str(raw.cluster, env("OURO_CLUSTER_API", "MESH_CLUSTER_API") ?? DEFAULTS.cluster),
    ipfs: str(raw.ipfs, env("OURO_IPFS_API", "MESH_IPFS_API") ?? DEFAULTS.ipfs),
    gateway: str(raw.gateway, env("OURO_GATEWAY", "MESH_GATEWAY") ?? defaultGateway()),
    key: str(raw.key, DEFAULTS.key),
    naming,
    clusterUser: opt(raw.clusterUser) ?? opt(process.env.CLUSTER_USER),
    clusterPassword: opt(raw.clusterPassword) ?? opt(process.env.CLUSTER_PASSWORD),
  };
}

function opt(v: unknown): string | undefined {
  return typeof v === "string" && v ? v : undefined;
}

function str(v: unknown, fallback: string): string {
  return typeof v === "string" && v ? v : fallback;
}

function parseNaming(v: unknown): Naming | null {
  if (!v || typeof v !== "object") return null;
  const n = v as Record<string, unknown>;
  const type = n.type;
  const domain = n.domain;
  if ((type !== "hns" && type !== "ens") || typeof domain !== "string" || !domain) {
    throw new Error('naming needs { "type": "hns" | "ens", "domain": "..." }');
  }
  return { type, domain };
}

/** Read the first non-empty env var, so the new OURO_ prefix wins over MESH_. */
function env(...names: string[]): string | undefined {
  for (const name of names) {
    const value = opt(process.env[name]);
    if (value) return value;
  }
  return undefined;
}

/** The node's public HTTP port decides the default links the CLI prints. */
function defaultGateway(): string {
  const port = env("OURO_HTTP_PORT", "MESH_HTTP_PORT");
  if (!port || port === "80" || !/^\d+$/.test(port)) return "http://127.0.0.1";
  return `http://127.0.0.1:${port}`;
}
