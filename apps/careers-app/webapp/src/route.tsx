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

import { Navigate, type RouteObject } from "react-router-dom";

import { CareersSiteRedirect, DocumentsNotOpen, RequireSignIn } from "@app/RouteGuards";
import { DOCUMENTS_SUBMISSION_ENABLED } from "@config/constant";
import Layout from "@layout/Layout";
import NotFound from "@layout/pages/NotFound";
import type { RouteHandle } from "@utils/routeData";
import { View } from "@view/index";

// The pages of the app. A route's `handle` declares the store data its page reads; the layout loads it.
export const routes: RouteObject[] = [
  {
    element: <Layout />,
    errorElement: <NotFound />,
    children: [
      { path: "/", element: <View.landing /> },
      { path: "/jobs/*", element: <CareersSiteRedirect /> },
      {
        element: <RequireSignIn />,
        children: [
          // The address Asgardeo's "Sign in" links return to: it starts the sign-in, then opens the applications.
          { path: "/sign-in", element: <Navigate to="/applications" replace /> },
          {
            path: "/profile",
            element: <View.profile />,
            handle: { needs: ["profile"] } satisfies RouteHandle,
          },
          {
            path: "/applications",
            element: <View.applications />,
            handle: { needs: ["applications"] } satisfies RouteHandle,
          },
          {
            path: "/applications/:id",
            element: <View.applications />,
            handle: { needs: ["applications"] } satisfies RouteHandle,
          },
          {
            path: "/applications/:id/documents",
            element: DOCUMENTS_SUBMISSION_ENABLED ? <View.documents /> : <DocumentsNotOpen />,
            // While the step is closed the route only redirects, so it declares no needs of its own.
            handle: {
              needs: DOCUMENTS_SUBMISSION_ENABLED ? ["applications", "profile"] : [],
            } satisfies RouteHandle,
          },
        ],
      },
    ],
  },
  { path: "*", element: <NotFound /> },
];
