import { which, run } from "../run.js";
import type { Naming } from "../config.js";

/**
 * Point a Handshake name at a CID. Handshake names live on their own chain, so
 * this shells out to shoX (https://shox.dev) which owns the wallet and the
 * on-chain update. Nothing here touches keys directly.
 */
export async function publishHns(naming: Naming, cid: string, log: (m: string) => void): Promise<string> {
  if (!(await which("shox"))) {
    throw new Error(
      "shoX not found. Install it and run `shox import` once, or publish the record manually:\n" +
        `  contenthash = /ipfs/${cid} for ${naming.domain}`,
    );
  }
  log(`setting Handshake contenthash for ${naming.domain}`);
  await run("shox", ["set", naming.domain, "contenthash", `/ipfs/${cid}`]);
  return `hs://${naming.domain}`;
}
