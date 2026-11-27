FROM node:22-alpine AS build
WORKDIR /app
COPY package-lock.json package.json /app/
RUN npm ci
COPY . .
ARG REACT_APP_API_URL
RUN npm run build

# Unprivileged nginx: runs as user 101 (non-root) and listens on 8080.
FROM nginxinc/nginx-unprivileged:1.31-alpine
# apk needs root; switch back to the non-root user afterwards.
USER root
RUN apk upgrade --no-cache
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build /usr/share/nginx/html
USER 101
EXPOSE 8080