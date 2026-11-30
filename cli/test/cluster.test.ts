import { mkdtemp, symlink, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { addAndPin } from "../src/cluster.js";
import type { Config } from "../src/config.js";

function config(overrides: Partial<Config> = {}): Config {
  return {
    site: "/tmp/site",
    build: null,
    output: "",
    cluster: "http://127.0.0.1:9094",
    ipfs: "http://127.0.0.1:5001",
    gateway: "http://127.0.0.1",
    key: "self",
    naming: null,
    clusterUser: "mesh",
    clusterPassword: "not-a-real-secret",
    ...overrides,
  };
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("addAndPin credentials", () => {
  it("sends cluster credentials to the cluster, never to kubo", async () => {
    const dir = await mkdtemp(join(tmpdir(), "mesh-cluster-"));
    await writeFile(join(dir, "index.html"), "<h1>site</h1>");

    const calls: Array<{ url: string; auth: string | null }> = [];
    vi.stubGlobal("fetch", async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input);
      calls.push({ url, auth: new Headers(init?.headers).get("authorization") });
      if (url.includes(":9094")) throw new Error("cluster down");
      return new Response(JSON.stringify({ Hash: "bafybeigdyrzt" }), { status: 200 });
    });

    await addAndPin(config(), dir, () => {});

    const cluster = calls.find((c) => c.url.includes(":9094"));
    const kubo = calls.find((c) => c.url.includes(":5001"));
    expect(cluster?.auth).toMatch(/^Basic /);
    expect(kubo?.auth).toBeNull();
  });

  it("includes symlinked files in the upload", async () => {
    const dir = await mkdtemp(join(tmpdir(), "mesh-cluster-"));
    await writeFile(join(dir, "index.html"), "<h1>site</h1>");
    await symlink("index.html", join(dir, "linked.html"));

    const names: string[] = [];
    vi.stubGlobal("fetch", async (_input: RequestInfo | URL, init?: RequestInit) => {
      const form = init?.body as FormData;
      for (const [, value] of form.entries()) names.push((value as File).name);
      return new Response(JSON.stringify({ Hash: "bafybeigdyrzt" }), { status: 200 });
    });

    await addAndPin(config(), dir, () => {});
    expect(names.some((n) => n.endsWith("/linked.html"))).toBe(true);
  });
});
