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

import { Navigate, Outlet, useLocation, useParams } from "react-router-dom";

import { useEffect } from "react";

import PreLoader from "@component/common/PreLoader";
import { CareersSiteUrl } from "@config/config";
import { useAppAuthContext } from "@context/AuthContext";
import { hasSignInError } from "@utils/profileService";

// Shows the pages inside it to signed-in candidates, and sends a guest to sign in.
export const RequireSignIn = () => {
  const { isSignedIn, appSignIn } = useAppAuthContext();
  const { search } = useLocation();

  // An error from Asgardeo on the address is not answered with another sign-in, which would loop. The landing page
  // shows it and asks the candidate.
  const signInRefused = hasSignInError(search);

  useEffect(() => {
    if (!isSignedIn && !signInRefused) appSignIn();
  }, [isSignedIn, signInRefused, appSignIn]);

  if (!isSignedIn && signInRefused) return <Navigate to={{ pathname: "/", search }} replace />;

  return isSignedIn ? <Outlet /> : <PreLoader isLoading message="Authenticating..." />;
};

// Sends the visitor to the wso2.com careers page, for the old job addresses of this app.
export const CareersSiteRedirect = () => {
  useEffect(() => {
    window.location.replace(CareersSiteUrl);
  }, []);

  return <PreLoader isLoading message="Taking you to the careers page ..." />;
};

// While the documents step is closed, an address that opens it goes back to the application.
export const DocumentsNotOpen = () => {
  const { id } = useParams<{ id: string }>();
  return <Navigate to={`/applications/${id}`} replace />;
};
