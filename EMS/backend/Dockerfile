FROM node:22.23-alpine
ENV NODE_ENV=production
WORKDIR /app
COPY package.json package-lock.json /app/
RUN npm ci --omit=dev
COPY --chown=node:node . .
USER node
EXPOSE 5000
CMD ["node", "server.js"]