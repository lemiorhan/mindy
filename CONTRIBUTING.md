# Contributing to Mindy

Thank you for helping. This file says how to build Mindy, how to test a change, and what a
pull request needs.

## Before you start

For anything bigger than a small fix, open an issue first and describe what you want to
change. Mindy's product decisions are written down in `docs/kararlar.md`, and the decisions
that are expensive to reverse in `docs/adr/`. Both are in Turkish. A change that goes
against one of them starts with a discussion of that decision.

## Building

You need macOS 27, Xcode 27.1 (Swift 6.4) and XcodeGen (`brew install xcodegen`).

```sh
xcodegen generate
xcodebuild -project Mindy.xcodeproj -scheme Mindy -destination 'platform=macOS' \
  -derivedDataPath .build/xcode build
```

`Mindy.xcodeproj` is not in the repository. Run `xcodegen generate` again whenever
`project.yml` changes, or when you add or remove a file.

## Testing

- Model tests. They do not open any UI:

  ```sh
  swift test --package-path MindyCore
  ```

  Add `--filter <TestName>` to run one test.

- UI tests, with XCUITest:

  ```sh
  xcodebuild -project Mindy.xcodeproj -scheme Mindy -destination 'platform=macOS' \
    -derivedDataPath .build/xcode test
  ```

  Add `-only-testing:MindyUITests/<Class>/<test>` to run one test. UI tests take over the
  screen, so run them while you are not using the Mac. A floating window of another app
  over Mindy's window makes them fail.

- The Python scripts in `tools/`:

  ```sh
  python3 -I -m unittest discover -s tools
  ```

A change to how Mindy behaves needs a test that fails without the change. Before you
open the pull request, break the code your test protects and check that the test fails.
Then put the code back.

## Test fixtures from real maps

Never commit a real mind map. A map from your own work goes into the repository only with
its content removed:

```sh
python3 -I tools/xmind_anonymize.py <original.xmind> MindyCore/Tests/MindyCoreTests/Fixtures/fixture-NN.xmind
python3 -I tools/xmind_count.py MindyCore/Tests/MindyCoreTests/Fixtures > MindyCore/Tests/MindyCoreTests/Fixtures/counts.json
```

Do not write down which original a fixture was made from. A file name is content too.

## Conventions

- Code, the app's interface, and the files at the top of the repository are in English,
  except `CLAUDE.md` and `GLOSSARY.md`. Those two and the documents in `docs/` are in
  Turkish.
- `GLOSSARY.md` gives every concept one name, and the "Kod isimleri" table in `CLAUDE.md`
  gives each one English name in code, such as `Node`, `Link` and `Link.isStructural`. Use
  these names in code, issues and pull requests.
- Write a comment only when deleting it would cost the reader something: why the code has
  this shape, which caller depends on it, which surprising behavior it guards against. Do
  not write what the line under it already says, and do not describe your change in a
  comment. That belongs in the pull request.
- Keep a pull request to one change.
- A new package dependency also goes into `Mindy/Credits.html` with its license text.
  `tools/release.sh` stops a release whose `Credits.html` does not name every package in
  `MindyCore/Package.resolved`.

## Pull requests

- Describe what changes for someone using Mindy, and why.
- Say which tests you ran, and for a change in behavior, which test fails without it.
- Add a line to the `Unreleased` section of `CHANGELOG.md` if users will notice the change.

## Releasing

Only the maintainer releases.

1. Set the version in `Mindy/Info.plist`, as `CFBundleShortVersionString`. The release
   script reads it from there.
2. In `CHANGELOG.md`, rename `## [Unreleased]` to `## [<version>] - <date>`, and start a new,
   empty `## [Unreleased]` above it.
3. Commit. `sh tools/release.sh` refuses to run while anything is uncommitted, because the
   archive's SHA-256 has to belong to a commit.
4. Run `sh tools/release.sh`. It builds Mindy, zips the app and prints the archive's path
   and SHA-256.
5. Tag the commit `v<version>`, push the tag, and attach the archive to a GitHub release
   for that tag.
6. In [lemiorhan/homebrew-mindy](https://github.com/lemiorhan/homebrew-mindy), set the
   cask's `version` and `sha256`.

For the first release the order matters: the release and the tap exist before this
repository goes public, so that the install command in the README works from the start.

`SECURITY.md` and the issue form send vulnerability reports to GitHub's private
vulnerability reporting, which is off until it is turned on and works only on a public
repository. Once the repository is public, turn it on with
`gh api -X PUT repos/lemiorhan/mindy/private-vulnerability-reporting`, and check it with
`gh api repos/lemiorhan/mindy/private-vulnerability-reporting`, which answers
`{"enabled":true}`.

## License

By contributing, you agree that your contribution is released under the
[MIT License](LICENSE).
