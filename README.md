# CodePeek

A Quick Look extension for macOS. Press Space on a source file to see it syntax-highlighted, or on an archive to see what is inside.

No settings, no footer, no web view.

## What it previews

- **Source code** in about 200 languages. highlight.js runs in JavaScriptCore and the result is drawn in a native text view. Colours are GitHub's light and dark palettes and follow the system appearance.
- **Dotfiles and files without an extension** (`.gitignore`, `.zshrc`, `Dockerfile`, `Makefile`, scripts), recognised by name or by their `#!` line.
- **Archives** as a sortable tree with sizes and dates: zip, rar, 7z, tar and its compressed forms, iso, cab, and zip-based packages such as jar, apk, ipa and cbz. They are read with the libarchive that ships with macOS.

Markdown, HTML, plain text, CSV and property lists are left to whatever already previews them.

## Install

Needs Xcode. There is no Xcode project; a script does the build.

```sh
./build.sh install     # build, copy to /Applications, register
./build.sh uninstall
```

The build signs with the first code-signing identity in your keychain. It falls back to ad hoc signing if there is none, which is untested.

If another Quick Look extension claims the same file types, macOS picks between them arbitrarily. Switch the other one off in System Settings, or remove it.

## Adding file types

Each list is a plain text file. Edit it and run `./build.sh install`.

| File | Maps |
|---|---|
| `Config/languages.txt` | extension to grammar |
| `Config/filenames.txt` | whole file name to grammar |
| `Config/archives.txt` | extensions treated as archives |

Grammars that highlight.js lacks (HCL, Vue, Svelte, Astro, ignore files) are in `Resources/grammars.js`.

## If a file type stops previewing

macOS gives every file a type identifier based on its extension, and Quick Look only hands a file to an extension that lists that exact identifier. The identifier comes from declarations made by the system and by every installed app, so installing or removing an app can change it.

`./build.sh install` looks the identifiers up again each time and prints any that changed. Running it is the fix. To see what a file is currently typed as:

```sh
mdls -name kMDItemContentType <file>
```

## Limits

- Files over 2 million characters are shown without colours. Only the first 20 MB of a file is shown.
- Listing an archive stops after 5 seconds.
- macOS types `.ts` as an MPEG-2 transport stream. CodePeek claims that type to preview TypeScript, and real video files fall back to the standard preview.
- fish and GDScript borrow the bash and Python grammars.
- Built and tested on macOS 27.2, Apple silicon only.

## Licence

MIT, see `LICENSE`.

Third-party code: [highlight.js](https://github.com/highlightjs/highlight.js) (BSD 3-Clause) and [highlightjs-zig](https://notabug.org/Ash/highlightjs-zig) (MIT), with their licences in `Resources/`. `scripts/update-hljs.sh` rebuilds the bundle from npm.
