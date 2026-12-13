# Telemetry collector (J09 phase 3). No dependencies: Node 22 and the platform fetch only.
FROM node:22-slim
WORKDIR /app
COPY services/collector/src ./services/collector/src
ENV NODE_ENV=production
USER node
CMD ["node", "services/collector/src/server.mjs"]
