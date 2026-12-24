#!/usr/bin/env node
// Which of the CLI's novels library.txt still follows.
//
// lnreader keeps a list of its own, and `update --all` goes by that one.
// A line taken out of library.txt by hand stays on it, so `--all` fetched
// novels nobody followed any more and put their books back on the shelf.

import { readFile } from "node:fs/promises";

const plain = (url) => String(url ?? "").replace(/\/+$/, "");

/// `update` takes a novel's number in `lnreader list`, counted from 1.
/// Its `plugin:path` would work too, but the CLI then loads every source
/// before it starts, and one that fails to load stops the whole update.
export function followedNumbers(refs, library) {
  const wanted = new Set(refs.map(plain));
  return library.flatMap((n, i) =>
    wanted.has(plain(`${n.pluginId}:${n.path}`)) || (n.url && wanted.has(plain(n.url))) ? [String(i + 1)] : []);
}

// For sync.sh:  lnreader list --json | node followed.mjs library.txt
if (import.meta.url === `file://${process.argv[1]}`) {
  let list = "";
  for await (const part of process.stdin) list += part;
  const refs = (await readFile(process.argv[2], "utf8"))
    .split("\n").map((l) => l.replace(/#.*$/, "").trim()).filter(Boolean);
  console.log(followedNumbers(refs, JSON.parse(list)).join("\n"));
}
