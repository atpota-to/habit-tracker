# Hosted (HTTP) tracker-mcp. Build: docker build -t tracker-mcp .
# Run:  docker run -p 8787:8787 tracker-mcp
FROM node:20-alpine
WORKDIR /app
COPY package.json package-lock.json* ./
RUN npm install --omit=dev --no-audit --no-fund
COPY src ./src
ENV PORT=8787
EXPOSE 8787
CMD ["node", "src/http.js"]
