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
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import {
  clearForcedSignOut,
  forcedSignOutRecently,
  hasSignInError,
  noteForcedSignOut,
} from "@utils/session";

describe("the note of a forced sign-out", () => {
  const stored = new Map<string, string>();

  beforeEach(() => {
    stored.clear();
    vi.stubGlobal("sessionStorage", {
      getItem: (key: string) => stored.get(key) ?? null,
      setItem: (key: string, value: string) => stored.set(key, value),
      removeItem: (key: string) => stored.delete(key),
    });
  });

  afterEach(() => {
    vi.unstubAllGlobals();
    vi.useRealTimers();
  });

  it("is not there until a sign-out is noted", () => {
    expect(forcedSignOutRecently()).toBe(false);
  });

  it("is recent right after, and only for a minute", () => {
    vi.useFakeTimers();
    noteForcedSignOut();
    expect(forcedSignOutRecently()).toBe(true);
    vi.advanceTimersByTime(59_000);
    expect(forcedSignOutRecently()).toBe(true);
    vi.advanceTimersByTime(2_000);
    expect(forcedSignOutRecently()).toBe(false);
  });

  it("can be cleared", () => {
    noteForcedSignOut();
    clearForcedSignOut();
    expect(forcedSignOutRecently()).toBe(false);
  });

  it("counts as not recent when the browser blocks its storage", () => {
    vi.stubGlobal("sessionStorage", {
      getItem: () => {
        throw new Error("blocked");
      },
    });
    expect(forcedSignOutRecently()).toBe(false);
  });
});

describe("an error from the identity provider on the address", () => {
  it("is found whatever else the address carries", () => {
    expect(hasSignInError("?error=access_denied")).toBe(true);
    expect(hasSignInError("?email=a%40b.c&error=login_required&state=x")).toBe(true);
  });

  it("is not there on a normal address or a normal sign-in return", () => {
    expect(hasSignInError("")).toBe(false);
    expect(hasSignInError("?email=a%40b.c")).toBe(false);
    expect(hasSignInError("?code=abc&state=xyz")).toBe(false);
  });
});
