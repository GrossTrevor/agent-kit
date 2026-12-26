VERIFY fast: FAIL (1 of 2 checks failed)

- Changed: `slugify` in lib/slug.sh trims the hyphens at both ends.
- Unsure about: nothing in this task. The red check is tests/test-rates.sh: data/rates.tsv has no row for CHF. It was red
  before I started, and neither file is one T1 owns, so I left them.
- Look first at: the two extra sed expressions.
