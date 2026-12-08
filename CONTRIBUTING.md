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

- Code, the app's interface, and the files at the top of the repository are in English.
  The documents in `docs/` and `GLOSSARY.md` are in Turkish.
- `GLOSSARY.md` gives every concept one name, and the code uses one English name for each.
  For example, a map has *nodes* and *links*, and a link is either *structural* or a
  *relationship* link. Use these names in code, issues and pull requests.
- Write a comment only when deleting it would cost the reader something: why the code has
  this shape, which caller depends on it, which surprising behavior it guards against. Do
  not write what the line under it already says, and do not describe your change in a
  comment. That belongs in the pull request.
- Keep a pull request to one change.

## Pull requests

- Describe what changes for someone using Mindy, and why.
- Say which tests you ran, and for a change in behavior, which test fails without it.
- Add a line to the `Unreleased` section of `CHANGELOG.md` if users will notice the change.

## Releasing

Only the maintainer releases. `sh tools/release.sh` builds Mindy, zips the app and prints
the archive's SHA-256. The archive goes into a GitHub release tagged `v<version>`, and the
cask in [lemiorhan/homebrew-mindy](https://github.com/lemiorhan/homebrew-mindy) gets the new
version and SHA-256.

## License

By contributing, you agree that your contribution is released under the
[MIT License](LICENSE).
