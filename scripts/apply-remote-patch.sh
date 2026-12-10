#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: apply-remote-patch.sh [--check] /path/to/deepseek-harness

Applies the provider-neutral remote patch to a DSH source checkout.
USAGE
}

CHECK_ONLY=0
if [[ "${1:-}" == "--check" ]]; then CHECK_ONLY=1; shift; fi
ROOT=${1:-}
[[ -n "$ROOT" ]] || { usage >&2; exit 2; }
ROOT=$(cd "$ROOT" && pwd)

required=(
  packages/client/ui-settings-models/src/client/locales.ts
  packages/client/ui-settings-models/src/client/index.ts
  packages/client/ui-settings-models/src/client/store.ts
  packages/client/ui-settings-models/tests/apply.client.spec.ts
  packages/bundle/base/cordis.patch.yml
  packages/bundle/web-app/cordis.patch.yml
)
for rel in "${required[@]}"; do
  [[ -f "$ROOT/$rel" ]] || { echo "missing expected upstream file: $rel" >&2; exit 1; }
done

if rg -n -i 'deepseek-official|onboardingReadiness|agent-default-model|provider:[[:space:]]*deepseek|model:[[:space:]]*deepseek-v4' \
  "$ROOT/packages/client/ui-settings-models" \
  "$ROOT/packages/bundle/base/cordis.patch.yml" \
  "$ROOT/packages/bundle/web-app/cordis.patch.yml" >/dev/null 2>&1; then
  echo "official-provider references found; patching known DSH source layout"
else
  echo "remote provider-neutral patch already appears applied"
  exit 0
fi

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  echo "check complete: changes are required"
  exit 3
fi

backup="$ROOT/.dsh-remote-backup/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$backup"
backup_file() {
  local rel=$1
  mkdir -p "$backup/$(dirname "$rel")"
  cp "$ROOT/$rel" "$backup/$rel"
}
for rel in "${required[@]}"; do backup_file "$rel"; done

python3 - "$ROOT" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])

def replace(rel, old, new):
    p = root / rel
    text = p.read_text()
    if old not in text:
        raise SystemExit(f"expected text not found in {rel}")
    p.write_text(text.replace(old, new, 1))

replace('packages/client/ui-settings-models/src/client/locales.ts', """  onboardingTitle: 'Add an API key to get started',
  onboardingDescription: 'Configure the official DeepSeek provider to start building.',
  onboardingLater: 'Configure later',
  onboardingSave: 'Save and continue',
  onboardingSaving: 'Saving…',
  keyRequired: 'Enter an API key to continue.',
""", '')
replace('packages/client/ui-settings-models/src/client/locales.ts', """  onboardingTitle: '添加一个 API Key 开始使用',
  onboardingDescription: '配置 DeepSeek 官方模型，即可开始使用。',
  onboardingLater: '稍后配置',
  onboardingSave: '保存并继续',
  onboardingSaving: '保存中…',
  keyRequired: '请输入 API 密钥后继续。',
""", '')

idx = root / 'packages/client/ui-settings-models/src/client/index.ts'
text = idx.read_text()
text = text.replace(' * the Models page plus the ordered internal-testing and official-DeepSeek\n * onboarding dialogs, whose UI shares this package\'s modal wrapper. The Host\n', ' * the Models page plus the ordered welcome notice, whose UI shares this\n * package\'s modal wrapper. The Host\n')
text = text.replace("import { DeepSeekOnboardingDialog } from './DeepSeekOnboardingDialog.tsx'\nimport type { DeepSeekOnboardingInjected } from './DeepSeekOnboardingDialog.tsx'\n", '')
start = text.index('  const deepSeekOnboardingInjected = ')
end = text.index('  // The scope\'s own memory mode', start)
text = text[:start] + text[end:]
block = """  ctx.slots.inject('settings.onboarding', () => ctx.slots.register({
    name: 'settings.onboarding',
    id: 'deepseek-official',
    order: 0,
    inject: deepSeekOnboardingInjected,
  }, DeepSeekOnboardingDialog))
"""
text = text.replace(block, '')
idx.write_text(text)

store = root / 'packages/client/ui-settings-models/src/client/store.ts'
text = store.read_text()
marker = '\n/** First-run onboarding readiness derived only from the shared Models join. */'
if marker in text:
    text = text[:text.index(marker)] + '\n'
store.write_text(text)

spec = root / 'packages/client/ui-settings-models/tests/apply.client.spec.ts'
text = spec.read_text()
text = text.replace("import { DeepSeekOnboardingDialog } from '../src/client/DeepSeekOnboardingDialog.tsx'\n", '')
text = text.replace('expect(onboarding).toHaveLength(2)', 'expect(onboarding).toHaveLength(1)')
text = text.replace("""    const deepSeek = onboarding.find(entry => entry.options.id === 'deepseek-official')!
    expect(deepSeek.component).toBe(DeepSeekOnboardingDialog)
    expect(deepSeek.options).toMatchObject({ id: 'deepseek-official', order: 0 })
    const deepSeekInjected = (
      deepSeek.inject as unknown as () => import('../src/client/DeepSeekOnboardingDialog.tsx').DeepSeekOnboardingInjected
    )()
    expect(deepSeekInjected.hooks.models).toBe(injected.controller.store)
    expect(deepSeekInjected.api).toBeDefined()

""", '')
text = text.replace("""  it('routes pushed credential invalidation into the shared onboarding join', async () => {
    const b = await bench()
    declare(b.slots)
    await b.ctx.plugin({ inject: [...inject], apply }).await()
    const entry = b.slots.entries('settings.onboarding')
      .find(candidate => candidate.options.id === 'deepseek-official')!
    const injected = (
      entry.inject as unknown as
      () => import('../src/client/DeepSeekOnboardingDialog.tsx').DeepSeekOnboardingInjected
    )()
    injected.controller.store.update((state) => { state.status = 'ready' })
    const load = vi.spyOn(injected.controller, 'load').mockResolvedValue()
    b.ctx.remote.$dispatch('credentials/reference-updated', ['DEEPSEEK_API_KEY'])
    expect(load).toHaveBeenCalledTimes(1)
  })

""", '')
spec.write_text(text)

base = root / 'packages/bundle/base/cordis.patch.yml'
text = base.read_text()
block = """    # The transport-independent default for Agents created by entry points.
    # Settings may supply a saved selection; consumers read it at creation time.
    - id: agent-default-model
      name: '@deepseek-ai/dsh-agent-default-model'
      config:
        provider: deepseek-official
        model: deepseek-v4-flash

"""
base.write_text(base.read_text().replace(block, ''))

web = root / 'packages/bundle/web-app/cordis.patch.yml'
text = web.read_text().replace("The base layer's agent-default-model service owns the default model.", 'The active profile/settings document owns model selection.')
web.write_text(text)

for rel in [
    'packages/client/ui-settings-models/src/client/DeepSeekOnboardingDialog.tsx',
    'packages/client/ui-settings-models/src/client/DeepSeekOnboardingDialog.module.css',
]:
    p = root / rel
    if p.exists(): p.unlink()
PY

echo "applied dsh-remote patch; backup: $backup"
