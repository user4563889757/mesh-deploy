# ouro-publish

Publish a static site to a mesh of volunteer IPFS nodes: build, add, pin,
publish IPNS, and optionally point a Handshake or ENS name at the new CID.

The package installs three identical commands: `ouro-publish`, `ouro`, and
`mesh-deploy`.

## Use

```sh
npx ouro-publish ./site
```

A node must be running first. On the same machine the defaults
(`http://127.0.0.1:9094` for the cluster, `http://127.0.0.1:5001` for kubo)
point at the stack from `install.sh`.

Point a name at the new CID:

```sh
npx ouro-publish ./site --name docs.example        # Handshake
npx ouro-publish ./site --name ens:docs.eth        # ENS
```

Plan without changing anything:

```sh
npx ouro-publish ./site --dry-run
```

## Configure

`mesh.config.json` in the working directory:

```json
{
  "site": "./site",
  "build": "npm run build",
  "output": "dist",
  "cluster": "http://127.0.0.1:9094",
  "ipfs": "http://127.0.0.1:5001",
  "key": "self",
  "naming": { "type": "hns", "domain": "docs.example" },
  "clusterUser": "mesh",
  "clusterPassword": "from-your-.env"
}
```

Environment variables win over the file where noted: `OURO_CLUSTER_API` or
`MESH_CLUSTER_API`, `OURO_IPFS_API` or `MESH_IPFS_API`, `OURO_GATEWAY` or
`MESH_GATEWAY`, and `MESH_HTTP_PORT` for the default gateway port.

## Exit codes

- `0` — published (or dry run finished)
- `1` — runtime failure (cluster, IPFS, naming)
- `2` — usage error (unknown flag, missing value, bad `--name`)

## Licence

MIT. Source and node stack: <https://github.com/user4563889757/mesh-deploy>.
