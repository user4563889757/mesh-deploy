/** CID helpers needed to write ENS IPFS contenthash records. */

/** Ask the local kubo daemon for the CIDv1 form of any CID. */
export async function toCidV1(ipfsApi: string, cid: string): Promise<string> {
  if (cid.startsWith("b")) return cid;
  const url = new URL("/api/v0/cid/format", ipfsApi);
  url.searchParams.set("arg", cid);
  url.searchParams.set("f", "v1");
  const res = await fetch(url, { method: "POST" });
  if (!res.ok) throw new Error(`CID conversion failed (${res.status})`);
  const data = (await res.json()) as { CidStr?: string };
  if (!data.CidStr) throw new Error("CID conversion returned no value");
  return data.CidStr;
}

const B32 = "abcdefghijklmnopqrstuvwxyz234567";

/** Decode a lowercase base32 CIDv1 (multibase prefix "b") into its multihash bytes. */
export function decodeCidV1(cid: string): Uint8Array {
  if (!cid.startsWith("b")) throw new Error(`expected a CIDv1 base32 string, got ${cid}`);
  const body = cid.slice(1).toLowerCase();
  let bits = 0;
  let value = 0;
  const out: number[] = [];
  for (const ch of body) {
    const idx = B32.indexOf(ch);
    if (idx < 0) throw new Error(`invalid base32 character in CID: ${ch}`);
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.push((value >> bits) & 0xff);
    }
  }
  return Uint8Array.from(out);
}
