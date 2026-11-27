import { describe, expect, it } from "vitest";
import { decodeCidV1 } from "../src/cid.js";

const DAGPB_SHA256 = "bafybeigdyrzt5sfp7udm7hu76uh7y26nf3efuylqabf3oclgtqy55fbzdi";

describe("decodeCidV1", () => {
  it("decodes dag-pb sha256 to 36 multihash bytes", () => {
    const bytes = decodeCidV1(DAGPB_SHA256);
    expect(bytes.length).toBe(36);
    expect(Array.from(bytes.slice(0, 4))).toEqual([0x01, 0x70, 0x12, 0x20]);
  });

  it("rejects a non-base32 multibase", () => {
    expect(() => decodeCidV1("QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG")).toThrow(
      /CIDv1 base32/,
    );
  });

  it("rejects invalid base32 characters", () => {
    expect(() => decodeCidV1("b1!!")).toThrow(/invalid base32/);
  });
});
