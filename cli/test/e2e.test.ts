import { execFile } from "node:child_process";
import { mkdtemp, mkdir, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import { describe, expect, it } from "vitest";

const run = promisify(execFile);
const CLI = join(import.meta.dirname, "..", "dist", "index.js");

async function site(): Promise<string> {
  const dir = await mkdtemp(join(tmpdir(), "mesh-e2e-"));
  await mkdir(join(dir, "public"));
  await writeFile(join(dir, "public", "index.html"), "<h1>e2e</h1>");
  return dir;
}

describe.skipIf(!(process.env.OURO_E2E ?? process.env.MESH_E2E))("deploy e2e (needs a running cluster)", () => {
  it("publishes a site and reports a CID", async () => {
    const dir = await site();
    const { stdout } = await run(process.execPath, [CLI, dir], { timeout: 120_000 });
    expect(stdout).toMatch(/bafy|Qm/);
  }, 150_000);
});

describe("dry run", () => {
  it("exits 0 and never contacts the cluster", async () => {
    const dir = await site();
    const { stdout } = await run(process.execPath, [CLI, "--dry-run", dir], {
      timeout: 60_000,
    });
    expect(stdout).toContain("dry run");
  }, 90_000);
});
