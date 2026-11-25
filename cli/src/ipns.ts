import type { Config } from "./config.js";

export interface IpnsRecord {
  name: string;
  path: string;
}

/**
 * Publish a CID under the configured IPNS key using the local kubo RPC API.
 * The record is mutable; the CID behind it is not.
 */
export async function publishIpns(cfg: Config, cid: string, log: (m: string) => void): Promise<IpnsRecord> {
  const path = `/ipfs/${cid}`;
  const url = new URL("/api/v0/name/publish", cfg.ipfs);
  url.searchParams.set("arg", path);
  url.searchParams.set("key", cfg.key);
  url.searchParams.set("lifetime", "8760h");
  url.searchParams.set("allow-offline", "true");

  log(`publishing ${path} to IPNS key "${cfg.key}"`);
  const res = await fetch(url, { method: "POST" });
  if (!res.ok) {
    const body = await res.text().catch(() => "");
    throw new Error(`IPNS publish failed (${res.status}): ${body.slice(0, 300)}`);
  }
  const data = (await res.json()) as { Name?: string };
  if (!data.Name) throw new Error("IPNS publish returned no name");
  return { name: data.Name, path };
}

export function ipnsGatewayUrl(gateway: string, name: string): string {
  return `${gateway.replace(/\/+$/, "")}/ipns/${name}/`;
}

export function ipfsGatewayUrl(gateway: string, cid: string): string {
  return `${gateway.replace(/\/+$/, "")}/ipfs/${cid}/`;
}
