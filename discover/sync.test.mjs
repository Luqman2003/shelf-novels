// The scheduled update, against a stand-in for the CLI.
//
//   npm install && node --test sync.test.mjs

import test from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { chmod, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { followedNumbers } from "./followed.mjs";

const LIST = [
  { pluginId: "atsumaru", path: "uwl-", name: "Kept", url: "https://atsu.example/title/uwl-" },
  { pluginId: "novelbuddy", path: "removed", name: "Removed", url: "https://buddy.example/removed" },
  { pluginId: "cotereader", path: "/novel/3275", name: "Also kept", url: "https://cote.example/novel/3275" },
];

test("only the novels still in library.txt are numbered", () => {
  assert.deepEqual(followedNumbers(["cotereader:/novel/3275", "atsumaru:uwl-"], LIST), ["1", "3"]);
  assert.deepEqual(followedNumbers([], LIST), []);
});

test("a line that is a web address finds its novel", () => {
  assert.deepEqual(followedNumbers(["https://buddy.example/removed/"], LIST), ["2"]);
});

/// Runs one update and gives back how it ended and what the CLI was asked.
async function update({ library, list }) {
  const dir = await mkdtemp(join(tmpdir(), "shelf-sync-"));
  const bin = join(dir, "lnreader");
  await writeFile(bin, `#!${process.execPath}
const args = process.argv.slice(2);
require("node:fs").appendFileSync(${JSON.stringify(join(dir, "asked"))}, args.join(" ") + "\\n");
if (args[0] === "list") console.log(${JSON.stringify(JSON.stringify(list))});
`);
  await chmod(bin, 0o755);
  await writeFile(join(dir, "library.txt"), library);
  const port = 20000 + Math.floor(Math.random() * 20000);
  const child = spawn(process.execPath, [new URL("./server.mjs", import.meta.url).pathname], {
    env: {
      PATH: process.env.PATH, DATA_DIR: dir, LIBRARY_FILE: join(dir, "library.txt"), BOOKS_DIR: join(dir, "books"),
      LNREADER_BIN: bin, DISCOVER_PORT: String(port), DISCOVER_HOST: "127.0.0.1", SYNC_INTERVAL_HOURS: "0",
    },
    stdio: ["ignore", "pipe", "inherit"],
  });
  try {
    await new Promise((resolve, reject) => {
      child.stdout.on("data", (d) => String(d).includes("discover shim on") && resolve());
      child.on("exit", (code) => reject(new Error(`the service stopped (${code})`)));
    });
    const base = `http://127.0.0.1:${port}`;
    let job = await (await fetch(`${base}/sync`, { method: "POST" })).json();
    const end = Date.now() + 10_000;
    while (job.state === "running" && Date.now() < end) {
      await new Promise((r) => setTimeout(r, 50));
      job = await (await fetch(`${base}/jobs/${job.jobId}`)).json();
    }
    const asked = (await readFile(join(dir, "asked"), "utf8").catch(() => "")).split("\n");
    return { job, updates: asked.filter((l) => l.startsWith("update")) };
  } finally {
    child.kill("SIGKILL");
    await rm(dir, { recursive: true, force: true });
  }
}

test("an update leaves out a novel that was taken off library.txt", async () => {
  const { job, updates } = await update({ library: "atsumaru:uwl-  # Kept\ncotereader:/novel/3275\n", list: LIST });
  assert.equal(job.state, "done", job.error);
  assert.deepEqual(updates, ["update 1 3"]);
});

test("following nothing updates nothing", async () => {
  const { job, updates } = await update({ library: "# none yet\n", list: LIST });
  assert.equal(job.state, "done", job.error);
  assert.deepEqual(updates, []);
});

test("a list that can’t be read is an error, not up to date", async () => {
  const { job, updates } = await update({ library: "atsumaru:uwl-\n", list: [] });
  assert.equal(job.state, "error");
  assert.match(job.error, /couldn’t be found/);
  assert.deepEqual(updates, []);
});
