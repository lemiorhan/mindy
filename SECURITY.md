# Security

## Supported versions

Only the latest release of Mindy gets security fixes.

## Reporting a vulnerability

Please do not open a public issue. Report it privately on GitHub instead: open the
repository's **Security** tab and choose **Report a vulnerability**.

Mindy reads files that other people may send you, so these are the reports that matter
most:

- a `.mindy` or `.xmind` file that crashes Mindy, hangs it, or makes it use memory without
  limit;
- a file that makes Mindy read or write outside the file being opened or saved;
- a file whose content Mindy runs or opens without you asking it to.

Include the Mindy version, the macOS version, and if you can, a file that shows the
problem. Remove anything private from that file first.
