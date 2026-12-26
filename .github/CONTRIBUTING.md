# Contributing to openimsg

Thanks for helping. Bug reports, ideas, documentation fixes and code are all welcome.

- **Found a bug?** [Open an issue](https://github.com/shivajreddy/openimsg/issues/new/choose).
- **Have a question or an idea?** Start a [discussion](https://github.com/shivajreddy/openimsg/discussions).
- **Found a security problem?** Report it [privately](SECURITY.md), not in an issue.

Never post real messages, phone numbers, passwords, tokens or profile files. Screenshots count too.

## Change the code

1. Follow [Build openimsg](../docs/building.md) to get a working build.
2. For anything bigger than a fix, open an issue or discussion first so nobody's work is wasted.
3. Make the change, and add a test if it could break again.
4. Run the tests listed in the build guide for the part you changed.
5. Open a pull request that says what changed for the person using the app.

## What we look for

- **Small and fast.** openimsg is about 1 MB and uses about 20 MB of memory. A new dependency or a background process needs a strong reason.
- **Private.** Credentials and messages go only to the server the user chose. No analytics.
- **Honest about sending.** If the app can't tell whether a message went out, it says so, keeps the draft and never retries by itself.
- **Usable without a mouse.** Everything works from the keyboard and makes sense to a screen reader.

By contributing, you agree that your work is released under the project's [MIT license](../LICENSE). Code in `direct/` falls under [its own license](../direct/LICENSE) instead.
