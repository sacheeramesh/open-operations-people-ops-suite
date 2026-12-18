# Module Overview

Builds a new joiner's onboarding email from their country and employment type's template
(`onboarding_email_templates`). `composeEmail` fills the `<!-- [FIRST_NAME] -->`,
`<!-- [LAST_NAME] -->` and `<!-- [YEAR] -->` placeholders, escaping names in the HTML body and
keeping the subject on one line, splits the template's cc into addresses and lists the attached
files. A placeholder it can't fill is an error, so a typo never reaches the joiner.
`missingTemplateMessage` says why a joiner has no onboarding email.

It takes plain records rather than the `ats` and `database` types, so it reads no database and
its tests need no configuration.
