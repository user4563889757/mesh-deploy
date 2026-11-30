import { execFile } from "node:child_process";
import { mkdtemp, readdir, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

const CLI = join(import.meta.dirname, "..", "dist", "index.js");

interface Result {
  code: number;
  stdout: string;
  stderr: string;
}

function cli(args: string[], cwd: string, env: NodeJS.ProcessEnv = {}): Promise<Result> {
  return new Promise((resolve) => {
    execFile(
      process.execPath,
      [CLI, ...args],
      { cwd, timeout: 60_000, env: { ...process.env, ...env } },
      (err, stdout, stderr) => {
        const code = err ? (typeof err.code === "number" ? err.code : 1) : 0;
        resolve({ code, stdout, stderr });
      },
    );
  });
}

async function site(): Promise<string> {
  const dir = await mkdtemp(join(tmpdir(), "mesh-cli-"));
  await writeFile(join(dir, "index.html"), "<h1>cli</h1>");
  return dir;
}

describe("exit codes and streams", () => {
  it("prints help on stdout and exits 0", async () => {
    const r = await cli(["--help"], await site());
    expect(r.code).toBe(0);
    expect(r.stdout).toContain("Usage");
    expect(r.stderr).toBe("");
  });

  it("treats an unknown option as a usage error (exit 2)", async () => {
    const r = await cli(["--nope"], await site());
    expect(r.code).toBe(2);
    expect(r.stderr).toMatch(/unknown option/);
    expect(r.stdout).toBe("");
  });

  it("exits 1 when an explicit config is missing", async () => {
    const r = await cli(["--config", "nope.json"], await site());
    expect(r.code).toBe(1);
    expect(r.stderr).toMatch(/cannot read/);
  });
});

describe("dry run", () => {
  it("writes nothing to the site directory", async () => {
    const dir = await site();
    const before = (await readdir(dir)).sort();
    const r = await cli(["--dry-run", dir], dir);
    expect(r.code).toBe(0);
    expect(r.stdout).toContain("dry run: nothing changed");
    expect((await readdir(dir)).sort()).toEqual(before);
  });
});

describe("--name", () => {
  it("treats a bare domain as Handshake", async () => {
    const dir = await site();
    const r = await cli(["--dry-run", "--name", "docs.example", dir], dir);
    expect(r.code).toBe(0);
    expect(r.stdout).toContain("naming   hns:docs.example");
  });

  it("accepts an explicit ens: prefix", async () => {
    const dir = await site();
    const r = await cli(["--dry-run", "--name", "ens:docs.eth", dir], dir);
    expect(r.code).toBe(0);
    expect(r.stdout).toContain("naming   ens:docs.eth");
  });

  it("rejects an empty domain (exit 2)", async () => {
    const dir = await site();
    const r = await cli(["--dry-run", "--name", "ens:", dir], dir);
    expect(r.code).toBe(2);
    expect(r.stderr).toMatch(/--name needs hns\|ens/);
  });
});

describe("gateway default", () => {
  it("uses MESH_HTTP_PORT when set", async () => {
    const dir = await site();
    const r = await cli(["--dry-run", dir], dir, { MESH_HTTP_PORT: "8088" });
    expect(r.code).toBe(0);
    expect(r.stdout).toContain("gateway  http://127.0.0.1:8088");
  });

  it("falls back to port 80 when MESH_HTTP_PORT is unset", async () => {
    const dir = await site();
    const r = await cli(["--dry-run", dir], dir, { MESH_HTTP_PORT: "" });
    expect(r.code).toBe(0);
    expect(r.stdout).toContain("gateway  http://127.0.0.1\n");
  });
});
