# Third-Party Notices

Leaf includes the third-party components listed below. Each is used under its own license, and the required notices are reproduced here.

Only licenses without copyleft terms are allowed: MIT, Apache-2.0, BSD, ISC, zlib, and SIL OFL for fonts. See [docs/adr/0010-licensing.md](docs/adr/0010-licensing.md).

Development tools that are not shipped inside the app (XcodeGen, swift-format, GitHub Actions) are listed in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#dependencies) and are not covered by this file.

---

## KeyboardShortcuts

- **Version:** 3.1.0 (commit 772133d9dbe800fdac0473226822994c5c162c58)
- **Source:** https://github.com/sindresorhus/KeyboardShortcuts
- **Used for:** global keyboard shortcuts and the shortcut recorder in Settings
- **License:** MIT

```
MIT License

Copyright (c) Sindre Sorhus <sindresorhus@gmail.com> (https://sindresorhus.com)

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## gemoji (data only)

- **Version:** v4.1.0
- **Source:** https://github.com/github/gemoji (`db/emoji.json`)
- **Used for:** emoji shortcodes and search tags, converted into `Sources/Editor/EmojiData.swift` by `scripts/update-emoji-data.sh`
- **License:** MIT

```
Copyright (c) 2019 GitHub, Inc.

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following
conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.
```
