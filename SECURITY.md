# Security policy

This policy tells you how to report a vulnerability in AzzyBot privately, and what happens after you do.
Thank you for helping to keep the project and its users safe.

## What this policy covers

- The [bot](https://github.com/Sella-GH/AzzyBot/tree/main/src), its container images on ghcr.io and Docker Hub, and the archive of each release.
- The scripts and workflows of this repository.

A weakness in a service or library that the bot builds on, such as [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus), [Lavalink](https://github.com/lavalink-devs/Lavalink) or [AzuraCast](https://github.com/AzuraCast/AzuraCast), belongs to that project, not here.
When it also changes what AzzyBot has to do, tell us once a fix exists.

## Supported versions

Only the newest version receives fixes.

## Reporting a vulnerability

Do not open a public issue, discussion or pull request about a vulnerability, and never post a password, a key or a host name anywhere.

1. Open [Report a vulnerability](https://github.com/Sella-GH/AzzyBot/security/advisories/new), also found in the **Security** tab of the repository.
   The report stays private to you and the maintainers until a fix is published.
2. Name the affected version or commit, the steps that reproduce the problem and what an attacker gains.
   Replace your secrets and host names with placeholders such as `<key>` and `<host>`.

## What happens next

The maintainers confirm the report, work on a fix with you, and agree with you on a date to publish it.
The fix is published with a GitHub security advisory, which can credit you if you wish.

## If your own secret leaked

A secret that was posted publicly, also in an issue that was deleted later, must be treated as known.
This holds for your bot token and your AzuraCast API keys, for example.
Revoke it where it was issued and create a new one, because removing the post is not enough.

## Related

- The rules that the code follows for secrets, logs and outside input are in the [security rules](https://github.com/Sella-GH/AzzyBot/blob/main/docs/000-handbook/080-security.md).
- The [code of conduct](https://github.com/Sella-GH/AzzyBot/blob/main/CODE_OF_CONDUCT.md) covers how people treat each other in this project.
