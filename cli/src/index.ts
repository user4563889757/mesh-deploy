#!/usr/bin/env node
import { resolve } from "node:path";
import { loadConfig, type Config, type Naming } from "./config.js";
import { buildSite } from "./build.js";
import { addAndPin } from "./cluster.js";
import { publishIpns, ipnsGatewayUrl, ipfsGatewayUrl } from "./ipns.js";
import { publishHns } from "./naming/hns.js";
import { publishEns } from "./naming/ens.js";
import { toCidV1 } from "./cid.js";

const VERSION = "0.1.0";

interface Flags {
  config?: string;
  cluster?: string;
  ipfs?: string;
  gateway?: string;
  dryRun: boolean;
  publish: boolean;
  naming: boolean;
  name?: Naming;
  help: boolean;
  version: boolean;
}

const HELP = `ouro ${VERSION} — publish a static site to a mesh of IPFS nodes

Usage:
  ouro [site] [options]

Options:
  -c, --config <file>   config file (default: mesh.config.json)
      --gateway <url>   gateway used for the printed links (default: $OURO_GATEWAY, $MESH_HTTP_PORT or http://127.0.0.1)
      --cluster <url>   cluster REST API (default: $OURO_CLUSTER_API (or $MESH_CLUSTER_API) or http://127.0.0.1:9094)
      --ipfs <url>      kubo RPC API (default: $OURO_IPFS_API (or $MESH_IPFS_API) or http://127.0.0.1:5001)
      --name <domain>   point a name at the CID: docs.example (Handshake) or ens:docs.eth
      --dry-run         show the plan, change nothing
      --no-publish      skip the IPNS publish step
      --no-name         skip the Handshake/ENS step
  -h, --help            show this help
  -v, --version         print the version

Steps: build -> add and pin -> IPNS -> name (hns | ens)
`;

/**
 * `--name docs.example` means Handshake; `--name ens:docs.eth` means ENS.
 * The prefix is optional because Handshake is the project's default.
 */
function parseName(value: string): Naming {
  const typed = value.startsWith("hns:") || value.startsWith("ens:");
  const domain = (typed ? value.slice(4) : value).trim();
  if (!domain || /\s/.test(domain)) {
    throw new Error("--name needs hns|ens and a domain, e.g. --name hns:docs.example");
  }
  return { type: typed ? (value.startsWith("ens:") ? "ens" : "hns") : "hns", domain };
}

function parseArgs(argv: string[]): { flags: Flags; site?: string | undefined } {
  const flags: Flags = {
    dryRun: false,
    publish: true,
    naming: true,
    help: false,
    version: false,
  };
  let site: string | undefined;

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i]!;
    const next = () => {
      const v = argv[i + 1];
      if (!v) throw new Error(`${arg} needs a value`);
      i += 1;
      return v;
    };
    switch (arg) {
      case "-h": case "--help": flags.help = true; break;
      case "-v": case "--version": flags.version = true; break;
      case "-c": case "--config": flags.config = next(); break;
      case "--gateway": flags.gateway = next(); break;
      case "--cluster": flags.cluster = next(); break;
      case "--ipfs": flags.ipfs = next(); break;
      case "--name": flags.name = parseName(next()); break;
      case "--dry-run": flags.dryRun = true; break;
      case "--no-publish": flags.publish = false; break;
      case "--no-name": flags.naming = false; break;
      default:
        if (arg.startsWith("-")) throw new Error(`unknown option: ${arg}`);
        if (site) throw new Error(`unexpected argument: ${arg}`);
        site = arg;
    }
  }
  return { flags, site };
}

async function main(argv: string[]): Promise<number> {
  let parsed: { flags: Flags; site?: string | undefined };
  try {
    parsed = parseArgs(argv);
  } catch (err) {
    console.error(`error: ${(err as Error).message}`);
    return 2;
  }
  const { flags, site } = parsed;
  if (flags.help) { process.stdout.write(HELP); return 0; }
  if (flags.version) { console.log(VERSION); return 0; }

  const cwd = process.cwd();
  const log = (m: string) => console.error(`· ${m}`);

  let cfg: Config;
  try {
    cfg = await loadConfig(cwd, flags.config);
    if (site) cfg = { ...cfg, site: resolve(cwd, site) };
    if (flags.cluster) cfg = { ...cfg, cluster: flags.cluster };
    if (flags.ipfs) cfg = { ...cfg, ipfs: flags.ipfs };
    if (flags.name) cfg = { ...cfg, naming: flags.name };
  } catch (err) {
    console.error(`error: ${(err as Error).message}`);
    return 1;
  }

  const gateway = flags.gateway ?? cfg.gateway;
  console.log(`site     ${cfg.site}`);
  console.log(`build    ${cfg.build ?? "(none)"}`);
  console.log(`cluster  ${cfg.cluster}`);
  console.log(`gateway  ${gateway}`);
  if (flags.dryRun) {
    console.log(`naming   ${cfg.naming ? `${cfg.naming.type}:${cfg.naming.domain}` : "(none)"}`);
    console.log("\ndry run: nothing changed");
    return 0;
  }

  try {
    const built = await buildSite(cfg, log);
    const pinned = await addAndPin(cfg, built.dir, log);
    console.log(`\ncid      ${pinned.cid}  (${pinned.method})`);
    console.log(`gateway  ${ipfsGatewayUrl(gateway, pinned.cid)}`);

    if (!flags.publish) return 0;
    const ipns = await publishIpns(cfg, pinned.cid, log);
    console.log(`ipns     ${ipns.name}`);
    console.log(`link     ${ipnsGatewayUrl(gateway, ipns.name)}`);

    if (!flags.naming || !cfg.naming) return 0;
    const name =
      cfg.naming.type === "hns"
        ? await publishHns(cfg.naming, pinned.cid, log)
        : await publishEns(cfg.naming, await toCidV1(cfg.ipfs, pinned.cid), { ipfsApi: cfg.ipfs }, log);
    console.log(`name     ${name}`);
    return 0;
  } catch (err) {
    console.error(`\nerror: ${(err as Error).message}`);
    return 1;
  }
}

main(process.argv.slice(2))
  .then((code) => process.exit(code))
  .catch((err) => {
    console.error(`fatal: ${(err as Error).message}`);
    process.exit(1);
  });
