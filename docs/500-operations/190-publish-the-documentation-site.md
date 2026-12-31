---
title: Publish the documentation site
type: runbook
summary: What the owner sets once on GitHub and at the DNS provider before the first publication of the documentation site, in order, and how to publish the site again by hand.
audience: [agent, human]
covers: [.github/workflows/site.yml]
last_reviewed: 2026-12-28
status: current
---

# Publish the documentation site

Use this runbook once before the site is published for the first time, and its last section when a publication failed.
[The documentation site](180-documentation-site.md#the-workflow) describes the workflow.

**Last run:** 2026-12-28, with an address of its own.
The certificate came only after the address was entered again, as in step 5.

## Before you start

- You are an administrator of the repository, because only an administrator sees these settings.
- The repository is public, or its plan has GitHub Pages for private repositories.
- With an address of your own, you can edit the DNS records of the domain, and GitHub has [verified the domain](https://docs.github.com/pages/configuring-a-custom-domain-for-your-github-pages-site/verifying-your-custom-domain-for-github-pages) for your account or organisation.
  The verification is needed once for each domain, and keeps others from publishing a site at one of its names.
- The workflow `site.yml` is on the default branch, because GitHub offers a start by hand only then.

## Set up GitHub Pages

1. Open *Settings*, *Pages* of the repository, and select *GitHub Actions* under *Source* ([publishing source](https://docs.github.com/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)).

   **Expect:** the page no longer asks for a branch.
   **Otherwise:** without the menu, the plan has no GitHub Pages for this repository.

2. Open *Settings*, *Environments*, and create the environment `github-pages` if the list does not have it.
   Under *Deployment branches and tags* select *Selected branches and tags*, delete every rule that is there, and add one branch rule ([environments](https://docs.github.com/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)):

   | Project | Rule |
   |---|---|
   | An application, whose site is published on a merge | `main` |
   | A library, whose site is published with a release | The pattern of its release branches, such as `release/*` |

   **Expect:** the environment lists this one rule.
   **Otherwise:** without a rule every branch can publish, and with a wrong one the job *Publish the site* fails before it starts.

3. Only with an address of your own: open *Settings*, *Pages*, enter `<name>.<your domain>` under *Custom domain* and save.
   Do this before step 4, because someone else could otherwise publish a site at a DNS record that no repository claims ([custom domains](https://docs.github.com/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site)).

   **Expect:** GitHub saves the address and reports that the DNS check failed, because the record is still missing.
   **Otherwise:** if GitHub says that the address is taken, another repository claims it, so remove it there first.

4. Only with an address of your own: create one DNS record at the provider of the domain.

   | Type | Name | Value |
   |---|---|---|
   | `CNAME` | `<name>` | `<owner>.github.io`, without the name of the repository |

   Never create a wildcard record such as `*.<your domain>`, because someone else could then publish a site at a name below the domain, even when the domain is verified.

   **Expect:** `nslookup <name>.<your domain>` names `<owner>.github.io`.
   **Otherwise:** wait, because a new record can take up to 24 hours.

5. Open *Settings*, *Pages* again, and select *Enforce HTTPS* ([HTTPS](https://docs.github.com/pages/getting-started-with-github-pages/securing-your-github-pages-site-with-https)).

   **Expect:** the box is selected.
   **Otherwise:** GitHub offers it only after it has the certificate, which can take up to 24 hours.
   If it is still missing then, remove the address, enter it again and save.

6. Publish the site as in [Publish the site by hand](#publish-the-site-by-hand).

## Publish the site by hand

1. Start the workflow on the branch whose state the site shall show, which is `main` for an application and the newest release branch for a library:

   ```bash
   gh workflow run site.yml --ref <branch>
   ```

   **Expect:** the jobs *Build the site* and *Publish the site* pass, and the second one shows the address.
   **Otherwise:** a failed first job has the same finding as `pwsh scripts/Invoke-LocalCheck.ps1 -Part site` on that branch.
   If the second one says that the branch is not allowed to deploy, correct the rule of step 2 of [Set up GitHub Pages](#set-up-github-pages).

2. Open the address, follow one entry of the menu and search for one word.

   **Expect:** the page, its icon and a result.
   **Otherwise:** a browser can show the old page for some minutes, so load it again without its cache.

## Undo

A wrong page is corrected with the next publication.
To take the whole site offline, open *Settings*, *Pages*, select *Unpublish site* in the menu beside the address, and delete the DNS record at once, because a record that no repository claims can be taken by someone else.

## Afterwards

- Link the site in the readme and as *Website* in the details of the repository.
