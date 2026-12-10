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
import { Footer as OxygenFooter } from "@wso2/oxygen-ui";

// The pages the footer links to.
const TERMS_OF_USE_URL = "https://choreolabs.com/terms-of-use/";
const PRIVACY_POLICY_URL = "https://choreolabs.com/privacy-policy";

// The footer, pinned below the page.
const Footer = () => (
  <OxygenFooter sx={{ flexShrink: 0, px: { xs: 1.5, sm: 2, md: 3 } }}>
    <OxygenFooter.Copyright>
      © {new Date().getFullYear()} Choreo Labs LLC. All rights reserved.
    </OxygenFooter.Copyright>
    <OxygenFooter.Link href={TERMS_OF_USE_URL} target="_blank" rel="noopener noreferrer">
      Terms & Conditions
    </OxygenFooter.Link>
    <OxygenFooter.Link href={PRIVACY_POLICY_URL} target="_blank" rel="noopener noreferrer">
      Privacy Policy
    </OxygenFooter.Link>
  </OxygenFooter>
);

export default Footer;
