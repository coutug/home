import assert from "node:assert/strict"
import { execFileSync, spawnSync } from "node:child_process"
import { mkdtempSync, mkdirSync, writeFileSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import test from "node:test"

const script = new URL("../home/programs/opencode-config-diff.sh", import.meta.url).pathname

test("reports JSON drift and unmanaged plugin/skill additions without changing files", () => {
  const root = mkdtempSync(join(tmpdir(), "opencode-config-diff-"))
  try {
    const reference = join(root, "reference")
    const managed = join(root, "managed")
    const local = join(root, "config", "opencode")
    for (const directory of [
      reference, managed, local,
      join(local, "plugins"), join(local, "skills", "new"),
      join(managed, ".config", "opencode", "plugins"),
    ]) mkdirSync(directory, { recursive: true })
    writeFileSync(join(reference, "opencode.jsonc"), '{"plugins":[]}\n')
    writeFileSync(join(local, "opencode.jsonc"), '{"plugins":["new"]}\n')
    writeFileSync(join(reference, "cli.json"), '{}\n')
    writeFileSync(join(local, "cli.json"), '{}\n')
    writeFileSync(join(local, "plugins", "existing.ts"), "managed\n")
    writeFileSync(join(managed, ".config", "opencode", "plugins", "existing.ts"), "managed\n")
    writeFileSync(join(local, "plugins", "new.ts"), "new\n")
    writeFileSync(join(local, "skills", "new", "SKILL.md"), "new\n")

    const result = spawnSync("bash", [script, reference, managed], {
      env: { ...process.env, XDG_CONFIG_HOME: join(root, "config") },
      encoding: "utf8",
    })
    assert.equal(result.status, 1)
    assert.match(result.stdout, /\+\{"plugins":\["new"\]\}/)
    assert.match(result.stdout, /Local addition: plugins\/new.ts/)
    assert.match(result.stdout, /Local addition: skills\/new\/SKILL.md/)
    assert.doesNotMatch(result.stdout, /Local addition: plugins\/existing.ts/)
    assert.equal(execFileSync("cat", [join(local, "opencode.jsonc")], { encoding: "utf8" }), '{"plugins":["new"]}\n')
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
