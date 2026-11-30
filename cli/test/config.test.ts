import { mkdtemp, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { loadConfig } from "../src/config.js";

async function makeDir(files: Record<string, string> = {}): Promise<string> {
  const dir = await mkdtemp(join(tmpdir(), "mesh-cfg-"));
  for (const [name, body] of Object.entries(files)) {
    await writeFile(join(dir, name), body);
  }
  return dir;
}

const saved = { ...process.env };
afterEach(() => {
  process.env = { ...saved };
});

describe("loadConfig", () => {
  it("falls back to defaults when no config file exists", async () => {
    delete process.env.MESH_CLUSTER_API;
    delete process.env.MESH_IPFS_API;
    const dir = await makeDir();
    const cfg = await loadConfig(dir);
    expect(cfg.site).toBe(dir);
    expect(cfg.cluster).toBe("http://127.0.0.1:9094");
    expect(cfg.ipfs).toBe("http://127.0.0.1:5001");
    expect(cfg.key).toBe("self");
    expect(cfg.naming).toBeNull();
  });

  it("prefers OURO_ env vars over legacy MESH_ ones", async () => {
    process.env.MESH_CLUSTER_API = "http://legacy:9094";
    process.env.OURO_CLUSTER_API = "http://ouro:9094";
    const dir = await makeDir();
    const cfg = await loadConfig(dir);
    expect(cfg.cluster).toBe("http://ouro:9094");
  });

  it("prefers mesh.config.json values over env", async () => {
    process.env.MESH_CLUSTER_API = "http://env:9094";
    const dir = await makeDir({
      "mesh.config.json": JSON.stringify({ cluster: "http://file:9094", key: "site-key" }),
    });
    const cfg = await loadConfig(dir);
    expect(cfg.cluster).toBe("http://file:9094");
    expect(cfg.key).toBe("site-key");
  });

  it("derives the gateway from MESH_HTTP_PORT", async () => {
    delete process.env.OURO_GATEWAY;
    process.env.MESH_HTTP_PORT = "8088";
    const cfg = await loadConfig(await makeDir());
    expect(cfg.gateway).toBe("http://127.0.0.1:8088");
  });

  it("lets OURO_GATEWAY override host and port", async () => {
    process.env.MESH_HTTP_PORT = "8088";
    process.env.OURO_GATEWAY = "https://node.example";
    const cfg = await loadConfig(await makeDir());
    expect(cfg.gateway).toBe("https://node.example");
  });

  it("defaults the gateway to port 80", async () => {
    delete process.env.MESH_HTTP_PORT;
    delete process.env.OURO_GATEWAY;
    const cfg = await loadConfig(await makeDir());
    expect(cfg.gateway).toBe("http://127.0.0.1");
  });
});
