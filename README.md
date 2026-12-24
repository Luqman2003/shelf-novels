# shelf-novels

Light novels for [Shelf](https://github.com/Luqman2003/Shelf). Searches
the LNReader sources, downloads what you follow, and writes EPUBs into
the folder your catalog already serves.

It is an add-on, not a server of its own — the same relationship
[Suwayomi](https://github.com/Suwayomi/Suwayomi-Server) has for manga.
Install [shelf-server](https://github.com/Luqman2003/shelf-server)
first.

New to this? [The guide](https://luqman2003.github.io/shelf-server/novels)
goes one step at a time.

## What it does

- **Search** ~374 LNReader sources, from a web page or from the
  Discover tab in the app, instead of editing a file over SSH.
- **Follow** a novel, and pull new chapters on a timer.
- **Split volumes.** Some sources publish a whole volume as one
  "chapter", so the book arrives with one table-of-contents entry per
  volume and the real chapters buried inside as headings. Those get cut
  into one file per chapter.
- **Stamp the source ref** into each EPUB, under a declared custom
  vocabulary, so the app can tell two translations of the same novel
  apart. Book clubs are matched on that ref, not on the title.

## What it does not do

It does not serve a catalog. It writes files into `SHELF_DATA/books`
and OPDShelf — already running inside shelf-server — turns that folder
into OPDS. That division is on purpose: there is no reason to write a
second OPDS server when a good one is one container away.

## Install

shelf-server first. Then:

```bash
git clone https://github.com/Luqman2003/shelf-novels
cd shelf-novels
./install.sh ../shelf-server
```

The installer reads your shelf-server `.env` for the password, origin
and data folder, writes a matching `.env` here, and starts the
container. Point it at wherever your shelf-server checkout is.

To do it by hand, `cp .env.example .env`, fill in `SHELF_DATA`,
`ADMIN_PASSWORD` and `BASE_URL` from shelf-server, then
`docker compose up -d --build`.

## The two couplings, and why

**The data folder.** `SHELF_DATA` points at shelf-server's `data`
directory. This writes EPUBs into `data/books`; opdshelf serves what it
finds there; `data/library.txt` is what you follow. Shared volume, the
way a media folder is shared between Sonarr and Jellyfin.

**The network.** shelf-server creates a Docker network called `shelf`
and its Caddy routes `/discover` into it. This container joins that
network, which is what keeps `/` and `/discover` on **one origin**.
That matters more than it looks: the app resolves credentials and cover
authentication by origin, so two ports would mean two sources, two
passwords, and covers that silently fail to load.

Both must line up or compose will say so, rather than starting
half-wired.

**The password must match shelf-server's.** One origin, one secret.
`install.sh` copies it for you.

## The web page

Open `<your origin>/discover/` in a browser and sign in with your Shelf
login. Search, and press + on what you want. Adding carries on if you
close the page. What you add is written to the library folder and shows
up in the app; stopping leaves the books you already have.

The page only answers itself: a request that another website started is
refused, because your browser would send your login along with it.

## Pairing the app

The QR page lives here, at `<your origin>/discover/setup`. Open it on a
computer and point the iPhone's Camera at the code: it opens Shelf with
the address and password already filled in.

Without this add-on installed, shelf-server prints the same three
values at the end of its own installer and you type them in once. The
QR is a convenience, not the only way in.

## Running the pieces by hand

`sync.sh` does the pull outside Docker, for debugging or for a host
that already has `@lnreader/cli`:

```bash
BOOKS_DIR=/path/to/data/books LIBRARY_FILE=/path/to/data/library.txt ./sync.sh
```

`discover/chapterize.mjs` and `discover/stamp.mjs` both run standalone
against a single EPUB, which is the fastest way to see what they do to
a file.

## Configuration

Everything is in `.env.example`, commented. The ones worth knowing:

| Variable | What it is for |
| --- | --- |
| `SHELF_DATA` | shelf-server's `data` folder. Required. |
| `ADMIN_PASSWORD` | must match shelf-server's. Required. |
| `BASE_URL` | the origin the phone reaches. Same as shelf-server's. |
| `SYNC_INTERVAL_HOURS` | how often to pull new chapters. `0` turns it off. |
| `CHAPTERIZE_MIN_SECTIONS` | raise it to make volume-splitting more cautious. |

## A note on content

This searches and downloads from sites it does not own, run by people
who did not agree to it. Use it for what you would otherwise be reading
in a browser on the same sites, keep the volume down, and support the
official releases where they exist.

## Licence

MIT. See `LICENSE`.
