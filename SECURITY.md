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
- a file whose content Mindy runs or opens without you asking it to;
- a program or a web page that reads or changes a map through Mindy's local server
  without the map's key (below).

Include the Mindy version, the macOS version, and if you can, a file that shows the
problem. Remove anything private from that file first.

## Claude and the local server

Mindy opens a small HTTP server the first time a terminal panel starts Claude Code. It
listens only on `127.0.0.1`, on a port the system picks. Each map window has a random key
of its own, and the server answers only requests that carry a window's key and no
`Origin` header, so a web page cannot reach it. The key reaches Claude Code in two files
in your temporary folder, which only your user can read; they are deleted when the
window closes.

When you use Claude in the terminal panel, Claude Code sends what it reads to Anthropic:
the titles, notes, web addresses and markers of the map's nodes, and the texts of its
links. Images are not sent.
Without Claude Code nothing leaves your Mac.
