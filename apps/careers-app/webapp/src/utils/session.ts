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

// What the app remembers about sign-ins in the browser tab, and what it reads from the address after one.

const FORCED_SIGN_OUT_KEY = "careers.forcedSignOutAt";
const FORCED_SIGN_OUT_WINDOW_MS = 60_000;

// Remembers that the app just signed the candidate out because the backend refused the session, so a sign-in that
// goes wrong the same way is not repeated for ever.
export const noteForcedSignOut = () => {
  try {
    sessionStorage.setItem(FORCED_SIGN_OUT_KEY, String(Date.now()));
  } catch {
    // Without storage the guard is not available.
  }
};

// Whether the candidate was signed out that way a moment ago.
export const forcedSignOutRecently = (): boolean => {
  try {
    return (
      Date.now() - Number(sessionStorage.getItem(FORCED_SIGN_OUT_KEY)) < FORCED_SIGN_OUT_WINDOW_MS
    );
  } catch {
    return false;
  }
};

const SIGN_IN_STARTED_KEY = "careers.signInStarted";

// Remembers that a sign-in was started from this app, so that the page the candidate returns to can load both the
// applications and the profile once. A refresh of a page, with the session still alive, starts no sign-in.
export const noteSignInStarted = () => {
  try {
    sessionStorage.setItem(SIGN_IN_STARTED_KEY, "1");
  } catch {
    // Without storage only the open page's data is loaded after a sign-in.
  }
};

// Whether a sign-in was started since the last time this was asked. The answer is true once.
export const consumeSignInStarted = (): boolean => {
  try {
    const started = sessionStorage.getItem(SIGN_IN_STARTED_KEY) === "1";
    sessionStorage.removeItem(SIGN_IN_STARTED_KEY);
    return started;
  } catch {
    return false;
  }
};

export const clearForcedSignOut = () => {
  try {
    sessionStorage.removeItem(FORCED_SIGN_OUT_KEY);
  } catch {
    // Nothing was stored.
  }
};

// Whether the address carries an error from the identity provider (access denied, a locked account and so on). A
// sign-in started again at once would be refused the same way, so the candidate is asked first.
export const hasSignInError = (search: string): boolean => new URLSearchParams(search).has("error");
