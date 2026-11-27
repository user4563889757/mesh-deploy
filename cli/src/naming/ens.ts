import type * as Ethers from "ethers";
import type { Naming } from "../config.js";
import { decodeCidV1 } from "../cid.js";

export interface EnsOptions {
  rpcUrl?: string;
  privateKey?: string;
  ipfsApi?: string;
}

/** ENSIP-7: 0xe3 0x01 marks an IPFS CIDv1 contenthash. */
const IPFS_NS = "0xe301";

export function contenthashHex(cidV1: string): string {
  const bytes = decodeCidV1(cidV1);
  return IPFS_NS + Buffer.from(bytes).toString("hex");
}

/**
 * Point an ENS name at a CID by writing its contenthash record.
 * Needs the optional `ethers` package, ENS_RPC_URL and ENS_PRIVATE_KEY.
 */
export async function publishEns(
  naming: Naming,
  cid: string,
  opts: EnsOptions,
  log: (m: string) => void,
): Promise<string> {
  const rpcUrl = opts.rpcUrl ?? process.env.ENS_RPC_URL;
  const privateKey = opts.privateKey ?? process.env.ENS_PRIVATE_KEY;
  if (!rpcUrl || !privateKey) {
    throw new Error(
      "ENS publishing needs ENS_RPC_URL and ENS_PRIVATE_KEY.\n" +
        `Or set the record by hand: contenthash = ipfs://${cid} on ${naming.domain}`,
    );
  }
  if (!cid.startsWith("b")) {
    throw new Error(`ENS needs a CIDv1 (bafy…), got ${cid}`);
  }

  let ethers: typeof Ethers;
  try {
    ethers = await import("ethers");
  } catch {
    throw new Error("ENS publishing needs `npm i ethers` in this project.");
  }

  log(`writing ENS contenthash for ${naming.domain}`);
  const provider = new ethers.JsonRpcProvider(rpcUrl);
  const signer = new ethers.Wallet(privateKey, provider);
  const resolver = await provider.getResolver(naming.domain);
  if (!resolver) throw new Error(`no resolver for ${naming.domain}`);

  const contract = new ethers.Contract(
    resolver.address,
    ["function setContenthash(bytes32 node, bytes hash)"],
    signer,
  );
  const setContenthash = contract.getFunction("setContenthash");
  const tx = await setContenthash(ethers.namehash(naming.domain), contenthashHex(cid));
  await tx.wait();
  return `ens://${naming.domain}`;
}
