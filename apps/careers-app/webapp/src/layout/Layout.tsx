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

import { Box } from "@wso2/oxygen-ui";
import { Outlet, useLocation, useMatches } from "react-router-dom";

import { useEffect, useRef, useState } from "react";

import SnackbarListener from "@component/common/SnackbarListener";
import { useAppAuthContext } from "@context/AuthContext";
import Footer from "@layout/footer/Footer";
import Header from "@layout/header/Header";

import { State } from "@/types/types";
import {
  applicationsFailed,
  clearUserData,
  loadApplications,
  loadProfile,
  profileFailed,
} from "@slices/careersSlice/careers";
import { RootState, useAppDispatch, useAppSelector } from "@slices/store";
import { consumeSignInStarted, noteForcedSignOut } from "@utils/profileService";
import { dataNeededBy } from "@utils/routeData";

// The frame of every page: the top bar, the page, and the footer. It also loads the candidate's data the open page
// needs, and signs the candidate out when the backend refuses the session.
const Layout = () => {
  const location = useLocation();
  const dispatch = useAppDispatch();
  const { getToken: getIdToken, isSignedIn, appSignOut } = useAppAuthContext();
  const applicationsState = useAppSelector((state: RootState) => state.careers.applicationsState);
  const profileState = useAppSelector((state: RootState) => state.careers.profileState);
  const sessionExpired = useAppSelector((state: RootState) => state.careers.sessionExpired);

  // Right after a sign-in, both the applications and the profile are loaded, so moving between the two pages does not
  // wait for the backend. A refresh of a page is not a sign-in, so it loads only what that page needs.
  const [loadAll, setLoadAll] = useState(false);
  useEffect(() => {
    if (!isSignedIn) setLoadAll(false);
    else if (consumeSignInStarted()) setLoadAll(true);
  }, [isSignedIn]);

  // The data the open route needs.
  const routeNeeds = dataNeededBy(useMatches());
  const needsApplications = loadAll || routeNeeds.applications;
  const needsProfile = loadAll || routeNeeds.profile;

  // Loads the data the open page needs, and both sets right after a sign-in.
  useEffect(() => {
    const loadApps = needsApplications && applicationsState === State.idle;
    const loadOwnProfile = needsProfile && profileState === State.idle;
    if (!isSignedIn || (!loadApps && !loadOwnProfile)) return;
    // Set when the effect is replaced before the token arrives.
    let cancelled = false;
    getIdToken()
      .then((token) => {
        if (cancelled) return;
        if (loadApps) dispatch(loadApplications(token));
        if (loadOwnProfile) dispatch(loadProfile(token));
      })
      .catch(() => {
        if (cancelled) return;
        if (loadApps) dispatch(applicationsFailed());
        if (loadOwnProfile) dispatch(profileFailed());
      });
    return () => {
      cancelled = true;
    };
  }, [isSignedIn, applicationsState, profileState, needsApplications, needsProfile, dispatch, getIdToken]);

  // Clears the candidate's data when nobody is signed in.
  useEffect(() => {
    if (!isSignedIn) dispatch(clearUserData());
  }, [isSignedIn, dispatch]);

  // Signs the candidate out when the backend refuses the ID token and a new one could not be had. The sign-out is
  // noted, so the entry page does not start the same sign-in again if the backend keeps refusing the session.
  useEffect(() => {
    if (!sessionExpired) return;
    dispatch(clearUserData());
    noteForcedSignOut();
    appSignOut();
  }, [sessionExpired, dispatch, appSignOut]);

  // Resets the scroll of the page container on a route change.
  const contentRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    contentRef.current?.scrollTo({ top: 0 });
  }, [location.pathname]);

  return (
    <Box sx={{ height: "100vh", display: "flex", flexDirection: "column" }}>
      <SnackbarListener />

      <Header />

      {/* Page content */}
      <Box ref={contentRef} sx={{ flex: 1, overflowY: "auto" }}>
        <Outlet />
      </Box>

      <Footer />
    </Box>
  );
};

export default Layout;
