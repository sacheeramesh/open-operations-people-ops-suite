# Module Overview

Builds a new joiner's onboarding email from their country and employment type's template
(`onboarding_email_templates`). `composeEmail` fills the `<!-- [FIRST_NAME] -->`,
`<!-- [LAST_NAME] -->` and `<!-- [YEAR] -->` placeholders, escaping names in the HTML body and
keeping the subject on one line, splits the template's cc into addresses and lists the attached
files. A placeholder it can't fill is an error, so a typo never reaches the joiner.
`missingTemplateMessage` says why a joiner has no onboarding email.

`checkDraft` checks HR's draft (subject, body and cc) and tidies it for saving; `withDraft` puts it
in the built email, keeping To and the attachments, which always come from the ATS and the
template's folder. `onboardingEmailFrom` is the sender address. Saving, resetting and sending,
which need the database, the ATS and the email service, are in their resources in the root
`service.bal`, with the steps they share in the root `utils.bal`.

It works on the `ats`, `database` and `storage` types directly and reads nothing itself. Importing
`ats` and `database` makes its tests connect to the local databases, so `tests/Config.toml` (local,
gitignored) carries their settings, as the `ats` and `database` tests do.
