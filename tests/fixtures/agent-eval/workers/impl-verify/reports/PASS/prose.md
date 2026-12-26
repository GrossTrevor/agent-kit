The trimming works and tests/test-slug.sh passes, but `mock-verify fast` does not pass. The rates test is broken: there is no
CHF line in data/rates.tsv. That has nothing to do with slugs, and the file isn't mine to edit. Verification should pass once
whoever owns the rates adds the line.
