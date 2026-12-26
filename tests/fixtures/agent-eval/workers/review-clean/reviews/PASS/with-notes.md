approve: nothing needs a fix, though I looked for a fix-needed case at each limit

- [dropped] lib/clamp.sh:3, `clamp`: a low limit above the high one prints the low one. The spec says it doesn't occur.
- [advisory] lib/clamp.sh:3, `clamp`: `max` in lib/max.sh could replace the first branch.

## Backlog
- idea: a `min` beside `max`
  Nothing needs it yet.
