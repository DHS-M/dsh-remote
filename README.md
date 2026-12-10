# dsh-remote

Provider-neutral remote packaging for [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness). This repository provides two supported paths:

- **Fresh install:** clone the official DSH source, apply the remote patch set, install dependencies, and build.
- **Existing checkout:** apply the same idempotent patch set to an already-installed DSH source tree.

The remote build does not require the official DeepSeek provider. It removes the hardcoded official-provider default model and first-run credential dialog, leaves model selection to the web Models page/profile settings, and keeps the generic Pi-compatible provider path available for integrations such as [`dsh-opencode-zen`](https://github.com/DHS-M/dsh-opencode-zen).

## What changes

The patch set:

1. Removes the official DeepSeek onboarding dialog and its locale copy.
2. Removes the onboarding readiness projection that searched for `deepseek-official`.
3. Keeps only the generic welcome notice in the settings onboarding slot.
4. Removes the base bundle's hardcoded `deepseek-official/deepseek-v4-flash` default.
5. Updates the web bundle comment to describe profile/settings-owned model selection.

This repository does **not** expose an upstream credential, bypass provider quotas, or turn the DSH server into an open proxy. Configure a provider you are authorized to use through the web Models page or a profile overlay.

## Quick install

```sh
curl -fsSL https://raw.githubusercontent.com/DHS-M/dsh-remote/main/install.sh | bash
```

The installer defaults to `~/dsh-remote-build`. Set `DSH_REMOTE_DIR` to choose another directory and `DSH_REMOTE_REF` to select an official DSH branch or tag.

```sh
DSH_REMOTE_DIR=$HOME/src/dsh-remote-build \
DSH_REMOTE_REF=main \
bash install.sh
```

The installer clones `deepseek-ai/deepseek-harness`, runs `scripts/apply-remote-patch.sh`, installs with pnpm, and builds the CLI/web artifacts using the upstream repository's own scripts. Review the script before running it in a production environment.

## Patch an existing checkout

```sh
./scripts/apply-remote-patch.sh /path/to/deepseek-harness
```

The patcher is idempotent. It checks each target before editing, creates `.dsh-remote-backup/` backups, removes the obsolete dialog files, and fails rather than silently rewriting an unexpected source version. Use `--check` for a read-only audit.

```sh
./scripts/apply-remote-patch.sh --check /path/to/deepseek-harness
```

## Run the remote web UI

After building the upstream checkout, start the web profile with authority explicitly enabled:

```sh
cd /path/to/deepseek-harness
node --import tsx/esm apps/cli/src/bin.ts web \
  --host 0.0.0.0 \
  --open-authority \
  --no-open
```

Put the service behind a trusted network boundary such as a private tunnel, access gateway, or firewall. `--open-authority` is intended for controlled deployments; do not publish an unprotected DSH instance to the public Internet.

## Configure a provider

Open **Settings → Models** in the web UI. Add a provider, enter its base URL/API protocol/model catalog, and configure credentials through the supported settings/credential surfaces. No DeepSeek-specific provider is selected automatically.

For the anonymous OpenCode-compatible route and anonymous Exa MCP search plugin, see [`DHS-M/dsh-opencode-zen`](https://github.com/DHS-M/dsh-opencode-zen). That integration is optional and is not inserted into the DSH base composition by this repository.

## Validation

From the DSH checkout:

```sh
pnpm install
pnpm exec vitest run packages/client/ui-settings-models/tests/apply.client.spec.ts
rg -n -i 'deepseek-official|official.*deepseek|deepseek.*official|onboardingReadiness' \
  packages/client/ui-settings-models packages/bundle
```

The final search should return no official-provider onboarding/default references in the patched areas. The official adapter package may still exist in an upstream checkout as an optional source package; this patch removes the mandatory UI/default wiring rather than deleting unrelated adapter implementation code.

## Repository layout

```text
install.sh                         fresh-checkout installer
scripts/apply-remote-patch.sh     idempotent source patcher
docs/index.html                    GitHub Pages documentation
.github/workflows/pages.yml       Pages deployment workflow
LICENSE                            MIT license
```

## License

MIT. The upstream DSH project remains governed by its own license and notices.
