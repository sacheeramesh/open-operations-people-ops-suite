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
import axios from "axios";

import {
  Application,
  ApplicationInterview,
  CandidateProfile,
  DocumentRequirements,
  DocumentsStatus,
  EditableProfileFields,
  OfferAnswer,
  OfferLetter,
  PersonalDetails,
} from "@/types/types";
import { AppConfig } from "@config/config";
import {
  OFFER_CONFLICT_ERROR,
  OFFER_EXPIRED_ERROR,
  OFFER_INVALID_ERROR,
  OFFER_NOT_FOUND_ERROR,
} from "@config/constant";
import { APIService } from "@utils/apiService";

// The calls to the careers backend. Each goes through the app's one HTTP client, which adds the candidate's ID token
// and renews it when the backend refuses it.

const api = () => APIService.getInstance();

const applicationUrl = (applicationId: string) =>
  `${AppConfig.serviceUrls.applications}/${encodeURIComponent(applicationId)}`;

// The signed-in candidate's own profile.
export async function fetchProfile(): Promise<CandidateProfile> {
  return (await api().get<CandidateProfile>(`${AppConfig.serviceUrls.candidates}/me`)).data;
}

// Saves the changes to the candidate's editable details.
export async function saveProfile(
  changes: Partial<EditableProfileFields>,
): Promise<CandidateProfile> {
  return (await api().patch<CandidateProfile>(`${AppConfig.serviceUrls.candidates}/me`, changes))
    .data;
}

const refused = (name: string, message: string) => Object.assign(new Error(message), { name });

// Records the candidate's answer to an offer. A 400 (with the reason the backend gives), a 404, a 409 and a 410 each
// become an error of their own.
export async function respondToOffer(applicationId: string, answer: OfferAnswer): Promise<void> {
  const body =
    answer.response === "accepted"
      ? { decision: "ACCEPTED" }
      : {
          decision: "DECLINED",
          declineReason: answer.reason,
          declineReasonAdditional: answer.comment || undefined,
        };
  try {
    await api().post(`${applicationUrl(applicationId)}/offer/decision`, body);
  } catch (error) {
    const status = axios.isAxiosError(error) ? error.response?.status : undefined;
    if (status === 400) {
      const reason = axios.isAxiosError(error)
        ? (error.response?.data as { message?: unknown })?.message
        : undefined;
      throw refused(
        OFFER_INVALID_ERROR,
        typeof reason === "string" && reason ? reason : "The answer was not accepted.",
      );
    }
    if (status === 404) throw refused(OFFER_NOT_FOUND_ERROR, "There is no offer to answer.");
    if (status === 409) throw refused(OFFER_CONFLICT_ERROR, "The offer cannot be answered.");
    if (status === 410) throw refused(OFFER_EXPIRED_ERROR, "The offer has expired.");
    throw error;
  }
}

// The letter of the offer of one of the candidate's applications; null when there is no letter to show.
export async function fetchOfferLetter(applicationId: string): Promise<OfferLetter | null> {
  try {
    return (await api().get<OfferLetter>(`${applicationUrl(applicationId)}/offer/letter`)).data;
  } catch (error) {
    if (axios.isAxiosError(error) && error.response?.status === 404) return null;
    throw error;
  }
}

// The interviews of one of the candidate's applications, in the order they take place.
export async function fetchInterviews(applicationId: string): Promise<ApplicationInterview[]> {
  return (await api().get<ApplicationInterview[]>(`${applicationUrl(applicationId)}/interviews`))
    .data;
}

// Whether the candidate has submitted the documents for one of their accepted offers, whether they can still change
// them, and what they saved.
export async function fetchDocumentsStatus(applicationId: string): Promise<DocumentsStatus> {
  return (await api().get<DocumentsStatus>(`${applicationUrl(applicationId)}/documents`)).data;
}

// How long a submission waits for the reply.
const DOCUMENT_UPLOAD_TIMEOUT_MS = 120_000;

// The documents a candidate is asked for, and the limits every file must meet.
export async function fetchDocumentRequirements(): Promise<DocumentRequirements> {
  return (await api().get<DocumentRequirements>(`${AppConfig.serviceUrls.documents}/requirements`))
    .data;
}

// Sends the chosen files, one per requested document, with the details and the declaration.
export async function submitDocuments(
  applicationId: string,
  files: Record<string, File>,
  details: PersonalDetails,
  changing = false,
): Promise<void> {
  const form = new FormData();
  form.append("declaration", "true");
  // The details go as one block.
  form.append("details", JSON.stringify(details));
  // Each file is sent under its document key, not its own name.
  Object.entries(files).forEach(([key, file]) => form.append(key, file, key));
  const url = `${applicationUrl(applicationId)}/documents`;
  const options = { timeout: DOCUMENT_UPLOAD_TIMEOUT_MS };
  // A first submission is a POST; a change is a PUT that carries only the replaced files.
  await (changing ? api().put(url, form, options) : api().post(url, form, options));
}

// The signed-in candidate's own applications.
export async function fetchApplications(): Promise<Application[]> {
  return (await api().get<Application[]>(AppConfig.serviceUrls.applications)).data;
}
