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
import axios, { AxiosHeaders, type AxiosInstance, type InternalAxiosRequestConfig } from "axios";

const REQUEST_TIMEOUT_MS = 15_000;

// The name of the error thrown when the backend refuses the ID token, or there is none to send.
export const SESSION_EXPIRED_ERROR = "SessionExpiredError";

const sessionEnded = () => {
  const expired = new Error("Your session has ended.");
  expired.name = SESSION_EXPIRED_ERROR;
  return expired;
};

// A request that already carries a renewed token. It is not renewed again: a second refusal ends the session.
type RenewedConfig = InternalAxiosRequestConfig & { tokenRenewed?: boolean };

// The one HTTP client of the app. Every request carries the candidate's ID token, read when the request is sent. A
// request the backend refuses with a 401 is sent once more with a renewed token; the session has ended when no new
// token can be had, or the new one is refused as well. With no token at all, a new one is asked for before the request
// is sent, and nothing is sent when there is none.
export class APIService {
  // Reads the current ID token, and renews it. Both are set by the sign-in code, which owns the session.
  private static getToken: (() => Promise<string>) | null = null;
  private static renewToken: (() => Promise<string>) | null = null;

  // The renewal that is running. Every request that needs a new token while it runs waits for it, so there is only one
  // at a time: a refresh token can be used only once.
  private static renewing: Promise<string> | null = null;

  private static readonly instance: AxiosInstance = APIService.create();

  public static getInstance(): AxiosInstance {
    return APIService.instance;
  }

  public static setTokenProvider(getToken: (() => Promise<string>) | null) {
    APIService.getToken = getToken;
  }

  public static setTokenRenewer(renewToken: (() => Promise<string>) | null) {
    APIService.renewToken = renewToken;
    // A renewal belongs to the session that started it.
    APIService.renewing = null;
  }

  // A new ID token, from the renewal already running when there is one. The session has ended when none can be had.
  private static renewOnce(): Promise<string> {
    const renew = APIService.renewToken;
    if (!renew) return Promise.reject(sessionEnded());
    if (!APIService.renewing) {
      const renewing = renew()
        .then(
          (fresh) => {
            if (!fresh) throw sessionEnded();
            return fresh;
          },
          (error: unknown) => {
            // The reason is kept for debugging a forced sign-out; the requests only learn that the session has ended.
            console.error("The ID token could not be renewed", error);
            throw sessionEnded();
          },
        )
        .finally(() => {
          if (APIService.renewing === renewing) APIService.renewing = null;
        });
      APIService.renewing = renewing;
    }
    return APIService.renewing;
  }

  // A token to send again a request refused with the given one. While a renewal runs, its token. Otherwise the current
  // token when it has changed since the request was sent, as it does once a renewal has finished, and a new one when
  // it has not.
  private static async tokenInPlaceOf(refused: string): Promise<string> {
    if (APIService.renewing) return APIService.renewing;
    const current = APIService.getToken ? await APIService.getToken() : "";
    if (current && current !== refused) return current;
    return APIService.renewOnce();
  }

  private static create(): AxiosInstance {
    const instance = axios.create({ timeout: REQUEST_TIMEOUT_MS });

    instance.interceptors.request.use(async (config: RenewedConfig) => {
      if (config.tokenRenewed) return config;
      let token = APIService.getToken ? await APIService.getToken() : "";
      if (!token) {
        token = await APIService.renewOnce();
        config.tokenRenewed = true;
      }
      config.headers.set("Authorization", `Bearer ${token}`);
      return config;
    });

    instance.interceptors.response.use(undefined, async (error: unknown) => {
      if (!axios.isAxiosError(error) || error.response?.status !== 401 || !error.config)
        throw error;
      const config = error.config as RenewedConfig;
      if (config.tokenRenewed) throw sessionEnded();
      const refused = String(config.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
      const fresh = await APIService.tokenInPlaceOf(refused);
      // The request is sent again as a copy, so the refused one keeps what it was sent with.
      const retry: RenewedConfig = {
        ...config,
        headers: new AxiosHeaders(config.headers),
        tokenRenewed: true,
      };
      retry.headers.set("Authorization", `Bearer ${fresh}`);
      return instance.request(retry);
    });

    return instance;
  }
}
