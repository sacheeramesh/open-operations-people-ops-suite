# Module Overview

Reads the onboarding email's attachments from a private Azure Blob container
(`onboardingStorageConfig`), over REST with a container SAS token that can only read and list.
`listFiles` lists the files directly inside a template's folder (`document_link`, e.g.
`LK/Permanent/`) and `readFile` reads one. Folders and file names are checked, so a bad template
row cannot reach other files, and the SAS token never appears in an error.
