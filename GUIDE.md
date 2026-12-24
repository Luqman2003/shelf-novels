# Working on shelf-novels

The light-novel fetcher. It scrapes novels with `@lnreader/cli`, builds
EPUBs, and writes them into shelf-server's `data/books` — where
OPDShelf picks them up and serves them.

**It publishes no feed of its own.** That is the whole shape: Sonarr
fills a folder, Jellyfin serves it. Keep it that way. If you find
yourself adding an OPDS route here, the thing you actually want is
already running next door.

This is a guide for changing it. The README is for installing it.

## The files

| File | Lines | What it is |
| --- | --- | --- |
| `discover/server.mjs` | ~975 | the shim: search, follow, job tracking, the `/discover` API |
| `discover/page.html`, `page.mjs` | ~1035, ~65 | the web page at `/discover/`, and the check that refuses requests other websites start |
| `discover/Manrope.ttf`, `Manrope-OFL.txt` | | the typeface the page uses, and its licence |
| `discover/chapterize.mjs` | ~355 | one scraped novel → one EPUB per volume |
| `discover/stamp.mjs` | ~225 | writes the source ref into the package document |
| `sync.sh` | ~140 | the nightly pull |
| `docker-compose.yml` | ~60 | joins shelf-server's network as an external |
| `install.sh` | ~145 | reads settings out of shelf-server's `.env` |

## The two files that are state

Both live in **`$SHELF_DATA`**, which is shelf-server's `data/`:

- **`library.txt`** — one novel per line as `plugin:path`. What the
  nightly sync updates. The app writes here through `/follow`.
- **`sources.txt`** — the shortlist of plugins a default search uses.

**Both failing is silent, which is the thing to know about this repo.**

A missing `sources.txt` does not error: `resolvePlugins` falls back to
every plugin, and the only symptom is that "Shortlist" takes three
minutes instead of two seconds. A missing `library.txt` is quieter
still — the sync reads an empty list and updates nothing, cheerfully,
forever. Both happened at once after the repo split, when the files
were left one directory up.

`install.sh` now carries them across from the old location, and the app
says so when the shim reports it searched `all` after being asked for
the shortlist. If you add another file of this kind, give it the same
treatment: fall back loudly, or not at all.

**The CLI keeps a list of its own**, in `library.db`, and `lnreader
update --all` goes by that one. A novel taken off `library.txt` by hand is
still on it, so the sync passes the CLI the numbers of the novels in
`library.txt` instead. Don't change it back to `--all`.

## Start here: the safe changes

### The shortlist

`sources.txt` in `$SHELF_DATA`. Six plugins, about two seconds. The
full English set is 221 and about three minutes, with roughly a quarter
erroring on any given query — which is normal and why the app says how
many didn't answer.

Add to it by searching every source and keeping whichever returned the
real novel rather than a fan-fiction spin-off.

### How often the sync runs

`SYNC_INTERVAL_HOURS` in `.env`.

### What a built EPUB looks like

`chapterize.mjs`. Volume splitting, chapter titles and the table of
contents are all there. It is the file to change if books come out
looking wrong, and it has no dependencies on the rest of the shim.

## How a search works

```
POST /search  {q, all?, plugins?, lang?}  → {jobId}
GET  /search/<jobId>                      → {state, scope, searched, total, failed, results}
POST /follow  {ref}                       → {jobId}
GET  /follow/<jobId>                       → {state, files, partial}
POST /unfollow {ref}                      → {removed}; the books stay
GET  /details?ref=                        → {title, author, summary, chapters, …}
GET  /jobs                                → every follow and sync, without logs
```

Jobs rather than a blocking request, because a full search is minutes
and a follow can be longer. The app polls and shows progress.

`scope` comes back as `"shortlist"` or `"all"`, and the app compares it
with what it asked for. That is the whole of the silent-fallback fix —
the server was always honest, nobody was reading it.

## The web page

`page.html`, `page.mjs`, `page.test.mjs` and the two Manrope files are the
same files in shelf-manga. Both services speak the same routes, so one page drives
both. Change it in one, copy it to the other.

Every route but the page itself goes through `isForeign` first. A
browser repeats a saved login on any request to this address, including
ones another website starts, so without it a page you visit could follow
a novel on your server. The app and `curl` send no browser headers and
pass. Test it with `node --test page.test.mjs` in `discover/`.

Following from the page also sends the title, saved after a `#` on the
line in `library.txt`. Everything that reads the file ignores it.

## The source ref is the contract

Every EPUB this builds gets `plugin:path` stamped into its package
document by `stamp.mjs`, under a vocabulary declared on `<package>`.
Readium hands it back in `otherMetadata`, and the app reads it the
first time a book is opened.

This is what makes book clubs possible. Two people holding
`lightnovelto:/novel/classroom-of-the-elite` hold the same words, so a
comment on a passage means the same thing to both. Two people holding
"Classroom of the Elite" from different sources do not — four sources
carry it, in different translations.

**If you change the stamping, change it in `stamp.mjs` only**, and
remember that books built before a change keep the old form. The app
answers "unknown" for an unstamped book rather than guessing from the
title, which is the mistake the ref exists to avoid.

## Things that will bite

- **`@lnreader/cli` is a dependency inside the image**, not something
  the host has. Changing its version is a rebuild.
- **The container needs the shelf network.** `install.sh` refuses to
  start if a Docker network named `shelf` is not already there, because
  that network belongs to shelf-server and starting without it gives
  you a shim Caddy cannot route to.
- **Scrapers fail constantly and that is fine.** A quarter of plugins
  erroring on a given query is normal; report it, don't retry forever.
- **The same password as shelf-server.** The app holds one secret per
  origin, not one per service. `install.sh` copies it rather than
  asking, because a drifted password is a Discover tab that 401s
  against a catalog that just let you in.
- **Writing into someone else's volume.** `$SHELF_DATA` is
  shelf-server's `data/`. Treat `books/` as shared and never delete
  anything in it that this repo did not write.

## Where things live

```
discover/server.mjs     the API the app talks to; routes near the bottom
discover/chapterize.mjs scraped chapters → EPUBs; volume splitting lives here
discover/stamp.mjs      the source ref; the book-club contract
discover/followed.mjs   which of the CLI's novels library.txt still follows
sync.sh                 the pull: update, rebuild, stamp, write
$SHELF_DATA/library.txt what the sync follows   (silent if missing)
$SHELF_DATA/sources.txt the search shortlist     (silent if missing)
$SHELF_DATA/books/      where EPUBs land; OPDShelf serves it
```
