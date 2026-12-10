// Copyright (c) 2026 WSO2 LLC. (https://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.

import react from "@vitejs/plugin-react";
import { resolve } from "path";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [react()],
  test: {
    // The Oxygen UI packages, and the MUI X packages it brings, import CSS files, which Vite has to process; Node cannot
    // load them on its own.
    server: { deps: { inline: [/@wso2\/oxygen-ui/, /@mui\/x-/] } },
  },
  server: {
    port: 3000,
    // Local development only: stands in for the Choreo gateway in front of the backend. With CAREERS_BACKEND_BASE_URL
    // set to "/api" in public/config.js, the browser calls this server (same origin, so no CORS), and the request is
    // passed to the backend on port 9090 with the ID token in x-jwt-assertion, the header the gateway sets. The backend
    // trusts that header, so it must never be reachable except through the gateway; `vite build` has no proxy.
    proxy: {
      "/api": {
        target: "http://localhost:9090",
        rewrite: (path) => path.replace(/^\/api/, ""),
        configure: (proxy) => {
          proxy.on("proxyReq", (proxyReq, req) => {
            const authorization = req.headers.authorization;
            if (authorization?.startsWith("Bearer ")) {
              proxyReq.setHeader("x-jwt-assertion", authorization.slice("Bearer ".length));
            }
          });
        },
      },
    },
  },
  build: {
    outDir: "build",
  },
  resolve: {
    alias: {
      "@root": resolve(__dirname, "."),
      "@src": resolve(__dirname, "src"),
      "@app": resolve(__dirname, "src/app"),
      "@assets": resolve(__dirname, "src/assets"),
      "@component": resolve(__dirname, "src/component"),
      "@config": resolve(__dirname, "src/config"),
      "@context": resolve(__dirname, "src/context"),
      "@layout": resolve(__dirname, "src/layout"),
      "@slices": resolve(__dirname, "src/slices"),
      "@view": resolve(__dirname, "src/view"),
      "@utils": resolve(__dirname, "src/utils"),
      "@/types": resolve(__dirname, "src/types"),
    },
  },
});
