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

import { APIService } from "@utils/apiService";
import { fetchOfferLetter, respondToOffer } from "@utils/careersApi";

// The calls read the app's config when they load, which needs a browser window.
vi.mock("@config/config", () => ({
  AppConfig: {
    serviceUrls: {
      candidates: "/candidates",
      applications: "/applications",
      documents: "/documents",
    },
  },
}));

// Stands in for the network: records each request and answers with the status the test gives.
const adapter = vi.fn<(config: InternalAxiosRequestConfig) => Promise<AxiosResponse>>();
const respondWith = (status: number, data: unknown = null) =>
  adapter.mockImplementation((config) => {
    const response = { data, status, statusText: String(status), headers: {}, config };
    return status < 400
      ? Promise.resolve(response)
      : Promise.reject(
          new AxiosError(String(status), AxiosError.ERR_BAD_REQUEST, config, null, response),
        );
  });
const sent = () => {
  const [config] = adapter.mock.calls[0];
  return {
    method: config.method,
    url: config.url,
    body: typeof config.data === "string" ? JSON.parse(config.data) : config.data,
    token: config.headers.get("Authorization"),
  };
};

beforeEach(() => {
  adapter.mockReset();
  APIService.getInstance().defaults.adapter = adapter;
  APIService.setTokenProvider(() => Promise.resolve("token"));
});

afterEach(() => {
  APIService.setTokenProvider(null);
});

describe("an answer to an offer", () => {
  beforeEach(() => {
    respondWith(201);
  });

  it("sends an acceptance to the decision address, with the candidate's token", async () => {
    await respondToOffer("a 1", { response: "accepted" });
    expect(sent()).toEqual({
      method: "post",
      url: "/applications/a%201/offer/decision",
      body: { decision: "ACCEPTED" },
      token: "Bearer token",
    });
  });

  it("sends a decline with its reason and the additional reason", async () => {
    await respondToOffer("a1", {
      response: "declined",
      reason: "Compensation",
      comment: "Too low",
    });
    expect(sent().body).toEqual({
      decision: "DECLINED",
      declineReason: "Compensation",
      declineReasonAdditional: "Too low",
    });
  });

  it("leaves out an empty additional reason", async () => {
    await respondToOffer("a1", { response: "declined", reason: "Other", comment: "" });
    expect(sent().body).toEqual({ decision: "DECLINED", declineReason: "Other" });
  });

  it.each([
    [404, "OfferNotFoundError"],
    [409, "OfferConflictError"],
    [410, "OfferExpiredError"],
  ])("turns a %i into %s", async (status, name) => {
    respondWith(status);
    await expect(respondToOffer("a1", { response: "accepted" })).rejects.toMatchObject({ name });
  });

  it("keeps the message the backend gives for a 400", async () => {
    respondWith(400, { message: "Choose a reason for declining." });
    await expect(respondToOffer("a1", { response: "accepted" })).rejects.toMatchObject({
      name: "OfferInvalidError",
      message: "Choose a reason for declining.",
    });
  });
});

describe("an offer letter", () => {
  it("is null when the application has none", async () => {
    respondWith(404);
    await expect(fetchOfferLetter("a1")).resolves.toBeNull();
  });
});
