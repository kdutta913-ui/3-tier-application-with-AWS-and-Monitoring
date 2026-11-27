FROM node:22-alpine AS build
WORKDIR /app
COPY package-lock.json package.json /app/
RUN npm ci
COPY . .
ARG REACT_APP_API_URL
RUN npm run build

FROM nginx:1.31-alpine 
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build /usr/share/nginx/html
RUN apk upgrade --no-cache
EXPOSE 80