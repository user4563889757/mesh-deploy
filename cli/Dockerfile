# CLI image for mesh-deploy. Runs from any machine that can reach a node's
# cluster REST API (no Docker socket, no local IPFS required):
#
#   docker build -t mesh-deploy ./cli
#   docker run --rm -v "$PWD/site:/site" \
#     -e MESH_CLUSTER_API=http://node:9094 \
#     -e CLUSTER_USER=mesh -e CLUSTER_PASSWORD=... \
#     mesh-deploy /site
FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts && npm install --no-save typescript@5
COPY tsconfig.json ./
COPY src ./src
RUN npx tsc -p tsconfig.json

FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts && npm cache clean --force
COPY --from=build /app/dist ./dist
USER 1000:1000
ENTRYPOINT ["node", "dist/index.js"]
