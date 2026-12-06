# Attribution

Honeycomb (蜂巢消消乐) is a native iOS reimplementation of **Hextris**.

- Upstream project: <https://github.com/Hextris/hextris>
- Upstream authors: Logan Engstrom, Garrett Finucane, Noah Moroze, Michael Yang
- Upstream licence: GNU General Public License v3.0

## What was taken from upstream

No upstream source code is copied into this repository. What is carried over
is the **game design and the numeric behaviour** of the original: the board
geometry, the match rule, the scoring and combo formulas, the difficulty curve
and the wave patterns. Every line of code here is new Swift, written against
the original's behaviour.

That still makes this a derivative work, so this project is released under the
**same GNU GPL v3.0** licence. See [LICENSE](LICENSE).

## Practical consequence

GPL v3 and the Apple App Store's terms are widely considered incompatible,
because the App Store imposes usage restrictions the GPL forbids and the
anti-tivoisation clauses conflict with App Store signing. If you intend to
publish this on the App Store, you need either:

1. permission from every upstream copyright holder to relicense, or
2. a clean-room rewrite that does not derive from Hextris.

Distributing it as open source, running it on your own devices, and using it
through TestFlight for development are not affected.
