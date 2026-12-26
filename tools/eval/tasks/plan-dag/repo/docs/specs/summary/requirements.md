# Sales summary: requirements

The shop wants one line a region from a day's sales file. A row is `region,product,cents`.

R1. THE function `valid_rows <file>` SHALL print the file's valid rows, in their order.

R2. IF a row doesn't have exactly three fields, or its third isn't a whole number THEN `valid_rows` SHALL leave it out.

R3. WHEN `valid_rows` left rows out THE function SHALL print how many on stderr, as in `2 rows skipped`.

R4. THE function `total_by_region` SHALL read valid rows on stdin and print `region,cents` for each region, sorted by region.

R5. WHEN the user runs `summary <file>` THE function SHALL print each region and its total as an amount, as in `north 12.50`.

R6. IF the file is missing THEN `summary` SHALL print nothing on stdout and return 2.

R7. THE table in README.md SHALL have a row for each of the three new functions.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | The summary works on a day's file | none |

## Out of scope

Refunds, and files with a header line.
