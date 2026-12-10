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
import { AxiosError, type AxiosResponse, type InternalAxiosRequestConfig } from "axios";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { APIService, SESSION_EXPIRED_ERROR } from "@utils/apiService";

// Stands in for the network: answers each request with the status the test gives for the token it carries.
const adapter = vi.fn<(config: InternalAxiosRequestConfig) => Promise<AxiosResponse>>();
const tokenOf = (config: InternalAxiosRequestConfig) => String(config.headers.get("Authorization"));
const answer = (
  config: InternalAxiosRequestConfig,
  status: number,
  data: unknown = null,
): Promise<AxiosResponse> => {
  const response = { data, status, statusText: String(status), headers: {}, config };
  return status < 400
    ? Promise.resolve(response)
    : Promise.reject(
        new AxiosError(String(status), AxiosError.ERR_BAD_REQUEST, config, null, response),
      );
};
// Accepts only the given token, and refuses any other with a 401.
const acceptOnly =
  (token: string, data: unknown = []) =>
  (config: InternalAxiosRequestConfig) =>
    answer(config, tokenOf(config) === `Bearer ${token}` ? 200 : 401, data);

const get = () =>
  APIService.getInstance()
    .get("/applications")
    .then((response) => response.data);
const sentTokens = () => adapter.mock.calls.map(([config]) => tokenOf(config));

// A failed renewal is logged; the tests keep the log quiet and read it from here.
const loggedError = vi.spyOn(console, "error");

beforeEach(() => {
  adapter.mockReset();
  loggedError.mockReset().mockImplementation(() => undefined);
  APIService.getInstance().defaults.adapter = adapter;
  APIService.setTokenProvider(() => Promise.resolve("old"));
});

afterEach(() => {
  APIService.setTokenProvider(null);
  APIService.setTokenRenewer(null);
});

describe("a request", () => {
  it("carries the ID token read when it is sent", async () => {
    adapter.mockImplementation(acceptOnly("old", [{ id: "1" }]));

    await expect(get()).resolves.toEqual([{ id: "1" }]);
    expect(sentTokens()).toEqual(["Bearer old"]);
  });

  it("asks for a new token first when there is none, and is not sent when none can be had", async () => {
    APIService.setTokenProvider(() => Promise.resolve(""));
    APIService.setTokenRenewer(vi.fn().mockRejectedValue(new Error("no session")));

    await expect(get()).rejects.toMatchObject({ name: SESSION_EXPIRED_ERROR });
    expect(adapter).not.toHaveBeenCalled();
  });

  it("is sent with a new token when there was none", async () => {
    APIService.setTokenProvider(() => Promise.resolve(""));
    APIService.setTokenRenewer(vi.fn().mockResolvedValue("fresh"));
    adapter.mockImplementation(acceptOnly("fresh"));

    await expect(get()).resolves.toEqual([]);
    expect(sentTokens()).toEqual(["Bearer fresh"]);
  });
});

describe("a request whose token was refused", () => {
  it("is sent again with a new token, and the candidate stays signed in", async () => {
    const renew = vi.fn().mockResolvedValue("fresh");
    APIService.setTokenRenewer(renew);
    adapter.mockImplementation(acceptOnly("fresh", [{ id: "1" }]));

    await expect(get()).resolves.toEqual([{ id: "1" }]);
    expect(renew).toHaveBeenCalledTimes(1);
    expect(sentTokens()).toEqual(["Bearer old", "Bearer fresh"]);
  });

  it("ends the session when no new token can be had, without sending the request again", async () => {
    const reason = new Error("no session");
    APIService.setTokenRenewer(vi.fn().mockRejectedValue(reason));
    adapter.mockImplementation((config) => answer(config, 401));

    await expect(get()).rejects.toMatchObject({ name: SESSION_EXPIRED_ERROR });
    expect(adapter).toHaveBeenCalledTimes(1);
    // Why the renewal failed is logged, so a forced sign-out can be traced.
    expect(loggedError).toHaveBeenCalledWith("The ID token could not be renewed", reason);
  });

  it("tries to renew again after a renewal failed", async () => {
    const renew = vi
      .fn()
      .mockRejectedValueOnce(new Error("offline"))
      .mockResolvedValueOnce("fresh");
    APIService.setTokenRenewer(renew);
    adapter.mockImplementation(acceptOnly("fresh"));

    await expect(get()).rejects.toMatchObject({ name: SESSION_EXPIRED_ERROR });
    await expect(get()).resolves.toEqual([]);
    expect(renew).toHaveBeenCalledTimes(2);
  });

  it("ends the session when the new token is refused as well, after one renewal", async () => {
    const renew = vi.fn().mockResolvedValue("fresh");
    APIService.setTokenRenewer(renew);
    adapter.mockImplementation((config) => answer(config, 401));

    await expect(get()).rejects.toMatchObject({ name: SESSION_EXPIRED_ERROR });
    expect(renew).toHaveBeenCalledTimes(1);
    expect(adapter).toHaveBeenCalledTimes(2);
  });

  it("ends the session when there is no way to renew", async () => {
    adapter.mockImplementation((config) => answer(config, 401));

    await expect(get()).rejects.toMatchObject({ name: SESSION_EXPIRED_ERROR });
    expect(adapter).toHaveBeenCalledTimes(1);
  });

  it("shares one renewal between requests that fail together", async () => {
    let finish: (token: string) => void = () => undefined;
    const renew = vi.fn(() => new Promise<string>((resolve) => (finish = resolve)));
    APIService.setTokenRenewer(renew);
    adapter.mockImplementation(acceptOnly("fresh"));

    const both = Promise.all([get(), get()]);
    await vi.waitFor(() => expect(renew).toHaveBeenCalledTimes(1));
    finish("fresh");
    await expect(both).resolves.toEqual([[], []]);
    expect(renew).toHaveBeenCalledTimes(1);
  });

  it("is sent again with the token already renewed when it is refused after that renewal finished", async () => {
    let current = "old";
    APIService.setTokenProvider(() => Promise.resolve(current));
    const renew = vi.fn(async () => {
      current = "fresh";
      return current;
    });
    APIService.setTokenRenewer(renew);
    // The second request is answered only after the first one's renewal has finished.
    let releaseSecond: () => void = () => undefined;
    const secondHeld = new Promise<void>((resolve) => (releaseSecond = resolve));
    let oldTokenRequests = 0;
    adapter.mockImplementation(async (config) => {
      if (tokenOf(config) === "Bearer old" && ++oldTokenRequests === 2) await secondHeld;
      return acceptOnly("fresh")(config);
    });

    const first = get();
    const second = get();
    await expect(first).resolves.toEqual([]);
    releaseSecond();
    await expect(second).resolves.toEqual([]);
    expect(renew).toHaveBeenCalledTimes(1);
  });

  it("waits for a running renewal when it is refused with another token", async () => {
    // One request is sent with the old token; the other finds no token, and starts a renewal.
    const reads = ["old", ""];
    let current = "old";
    APIService.setTokenProvider(() => Promise.resolve(reads.shift() ?? current));
    let renewalStarted: () => void = () => undefined;
    const started = new Promise<void>((resolve) => (renewalStarted = resolve));
    let finishRenewal: () => void = () => undefined;
    const renewalHeld = new Promise<void>((resolve) => (finishRenewal = resolve));
    const renew = vi.fn(async () => {
      renewalStarted();
      await renewalHeld;
      current = "fresh";
      return current;
    });
    APIService.setTokenRenewer(renew);
    // The old token is refused only once the renewal is running.
    adapter.mockImplementation(async (config) => {
      if (tokenOf(config) === "Bearer old") await started;
      return acceptOnly("fresh")(config);
    });

    const first = get();
    const second = get();
    await started;
    // Lets the refusal of the old token arrive while the renewal is still running.
    await new Promise((resolve) => setTimeout(resolve, 0));
    finishRenewal();
    await expect(first).resolves.toEqual([]);
    await expect(second).resolves.toEqual([]);
    expect(renew).toHaveBeenCalledTimes(1);
  });

  it("is sent again with a token renewed outside this client, without renewing it again", async () => {
    // The sign-in code renewed the token on its own after the request was sent with the old one.
    const reads = ["old"];
    APIService.setTokenProvider(() => Promise.resolve(reads.shift() ?? "fresh"));
    const renew = vi.fn().mockResolvedValue("newer");
    APIService.setTokenRenewer(renew);
    adapter.mockImplementation(acceptOnly("fresh"));

    await expect(get()).resolves.toEqual([]);
    expect(sentTokens()).toEqual(["Bearer old", "Bearer fresh"]);
    expect(renew).not.toHaveBeenCalled();
  });

  it("does not renew for an error that is not a refused token", async () => {
    const renew = vi.fn();
    APIService.setTokenRenewer(renew);
    adapter.mockImplementation((config) => answer(config, 500));

    await expect(get()).rejects.toMatchObject({ response: { status: 500 } });
    expect(renew).not.toHaveBeenCalled();
  });
});
